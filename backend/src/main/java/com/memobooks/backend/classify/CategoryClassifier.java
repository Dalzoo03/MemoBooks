package com.memobooks.backend.classify;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.ai.chat.messages.SystemMessage;
import org.springframework.ai.chat.messages.UserMessage;
import org.springframework.ai.chat.model.ChatModel;
import org.springframework.ai.chat.prompt.Prompt;
import org.springframework.ai.ollama.api.OllamaChatOptions;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * Experiment 3-A in Spring AI: qwen2.5:3b on local Ollama + guidelines system prompt + TF-IDF RAG (k=8).
 * Any failure (Ollama error, invalid JSON, schema violation) falls back to needs_review.
 */
@Service
public class CategoryClassifier {

    private static final Logger log = LoggerFactory.getLogger(CategoryClassifier.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final ChatModel chatModel;
    private final String model;
    private final int ragK;
    private final Map<String, String> categoryNames = new LinkedHashMap<>();
    private final String systemPrompt;
    private final TfidfRetriever retriever;

    @Autowired
    public CategoryClassifier(ChatModel chatModel,
                              @Value("${spring.ai.ollama.chat.model}") String model,
                              @Value("${memobooks.classifier.dataset-dir}") String datasetDir,
                              @Value("${memobooks.classifier.rag-k:8}") int ragK) throws IOException {
        this(chatModel, model, Path.of(datasetDir), ragK);
    }

    CategoryClassifier(ChatModel chatModel, String model, Path datasetDir, int ragK) throws IOException {
        this.chatModel = chatModel;
        this.model = model;
        this.ragK = ragK;
        for (JsonNode c : JSON.readTree(Files.readString(datasetDir.resolve("categories.json")))) {
            categoryNames.put(c.get("id").asString(), c.get("name").asString());
        }
        this.systemPrompt = buildSystemPrompt(Files.readString(datasetDir.resolve("guidelines.md")));
        List<TfidfRetriever.Example> train = Files.readAllLines(datasetDir.resolve("train_val.jsonl")).stream()
                .filter(l -> !l.isBlank())
                .map(JSON::readTree)
                .filter(n -> "train".equals(n.path("split").asString()))
                .map(n -> new TfidfRetriever.Example(n.get("text").asString(), n.get("decision").asString(),
                        n.path("category_id").isNull() ? null : n.path("category_id").asString()))
                .toList();
        this.retriever = new TfidfRetriever(train);
    }

    public String model() {
        return model;
    }

    public int ragDocs() {
        return retriever.size();
    }

    public Classification classify(String text) {
        long t0 = System.nanoTime();
        try {
            String raw = chatModel.call(new Prompt(
                    List.of(new SystemMessage(systemPrompt), new UserMessage(userPrompt(text))),
                    OllamaChatOptions.builder().model(model).format("json").temperature(0.0).numPredict(64).build()))
                    .getResult().getOutput().getText();
            return parse(raw, elapsedMs(t0));
        } catch (RuntimeException e) {
            log.warn("LLM call failed, falling back to needs_review: {}", e.toString());
            return Classification.needsReview(elapsedMs(t0));
        }
    }

    /** Same validation as parse_prediction() in eval_baseline.py; invalid -> needs_review. */
    Classification parse(String raw, long latencyMs) {
        JsonNode obj;
        try {
            obj = JSON.readTree(raw);
        } catch (RuntimeException e) {
            return Classification.needsReview(latencyMs);
        }
        if (obj == null || !obj.isObject()) return Classification.needsReview(latencyMs);
        String decision = obj.path("decision").isString() ? obj.get("decision").asString() : null;
        JsonNode cat = obj.path("category_id");
        String categoryId = cat.isString() ? cat.asString() : null;
        if (decision == null || !Classification.DECISIONS.contains(decision)) return Classification.needsReview(latencyMs);
        if (decision.equals("classified")) {
            if (categoryId == null || !categoryNames.containsKey(categoryId)) return Classification.needsReview(latencyMs);
            return new Classification(decision, categoryId, categoryNames.get(categoryId), latencyMs);
        }
        boolean nullish = cat.isMissingNode() || cat.isNull() || Set.of("", "null").contains(categoryId);
        return nullish ? new Classification(decision, null, null, latencyMs) : Classification.needsReview(latencyMs);
    }

    private String buildSystemPrompt(String guidelines) {
        String catLines = categoryNames.entrySet().stream()
                .map(e -> "- " + e.getKey() + ": " + e.getValue()).collect(Collectors.joining("\n"));
        return "너는 한국어 가계부 입력을 분류하는 AI다.\n"
                + "사용자 입력을 보고 반드시 아래 JSON 객체 하나만 출력하라. 설명이나 마크다운은 쓰지 마라.\n"
                + "{\"decision\": \"<classified|needs_review|not_expense|out_of_scope>\", "
                + "\"category_id\": \"<20개 카테고리 ID 중 하나 또는 null>\"}\n\n"
                + "규칙:\n"
                + "- decision이 classified이면 category_id는 반드시 아래 20개 중 하나다.\n"
                + "- decision이 needs_review, not_expense, out_of_scope이면 category_id는 반드시 null이다.\n\n"
                + "카테고리 목록:\n" + catLines
                + "\n\n상세 분류 가이드라인:\n" + guidelines;
    }

    private String userPrompt(String text) {
        List<TfidfRetriever.Example> examples = retriever.search(text, ragK);
        if (examples.isEmpty()) return text;
        StringBuilder sb = new StringBuilder("참고할 유사 분류 사례:");
        for (TfidfRetriever.Example ex : examples) {
            Map<String, Object> ans = new LinkedHashMap<>();
            ans.put("decision", ex.decision());
            ans.put("category_id", ex.categoryId());
            sb.append("\n- 입력: ").append(ex.text()).append(" -> ").append(pyJson(ans));
        }
        return sb.append("\n\n분류할 입력: ").append(text).toString();
    }

    /** Match Python json.dumps spacing ({"a": "b", "c": null}) so prompts equal the experiment's. */
    private static String pyJson(Map<String, Object> m) {
        return m.entrySet().stream()
                .map(e -> "\"" + e.getKey() + "\": " + (e.getValue() == null ? "null" : "\"" + e.getValue() + "\""))
                .collect(Collectors.joining(", ", "{", "}"));
    }

    private static long elapsedMs(long t0) {
        return (System.nanoTime() - t0) / 1_000_000;
    }
}
