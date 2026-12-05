package com.memobooks.backend.classify;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.file.Path;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.ai.chat.messages.AssistantMessage;
import org.springframework.ai.chat.model.ChatModel;
import org.springframework.ai.chat.model.ChatResponse;
import org.springframework.ai.chat.model.Generation;
import org.springframework.ai.chat.prompt.Prompt;

/** Unit tests with a stubbed ChatModel: prompt assembly, parsing, and fallback. No Ollama needed. */
class CategoryClassifierTest {

    static final Path DATASET = Path.of("../datasets/category-classification/v0.2");

    static CategoryClassifier withReply(String reply, AtomicReference<Prompt> seen) throws Exception {
        ChatModel stub = new ChatModel() {
            @Override
            public ChatResponse call(Prompt prompt) {
                if (seen != null) seen.set(prompt);
                if (reply == null) throw new IllegalStateException("ollama down");
                return new ChatResponse(List.of(new Generation(new AssistantMessage(reply))));
            }
        };
        return new CategoryClassifier(stub, "qwen2.5:3b", DATASET, 8);
    }

    @Test
    void loadsTrainSplitOnlyAndBuildsRagPrompt() throws Exception {
        var seen = new AtomicReference<Prompt>();
        var c = withReply("{\"decision\":\"classified\",\"category_id\":\"cafe_snack\"}", seen);
        assertThat(c.ragDocs()).isEqualTo(835);
        c.classify("스벅 아아 4500");
        String system = seen.get().getInstructions().get(0).getText();
        String user = seen.get().getInstructions().get(1).getText();
        assertThat(system).contains("- cafe_snack: 카페·간식").contains("상세 분류 가이드라인");
        assertThat(user).startsWith("참고할 유사 분류 사례:").endsWith("분류할 입력: 스벅 아아 4500");
        assertThat(user.lines().filter(l -> l.startsWith("- 입력: "))).hasSize(8);
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "{\"decision\":\"classified\",\"category_id\":\"cafe_snack\"} | classified   | cafe_snack | 카페·간식",
            "{\"decision\":\"needs_review\",\"category_id\":null}         | needs_review |            |",
            "{\"decision\":\"not_expense\",\"category_id\":null}          | not_expense  |            |",
            "{\"decision\":\"out_of_scope\"}                              | out_of_scope |            |",
    })
    void mapsFourDecisions(String reply, String decision, String categoryId, String category) throws Exception {
        Classification r = withReply(reply, null).classify("아무 입력");
        assertThat(r.decision()).isEqualTo(decision);
        assertThat(r.categoryId()).isEqualTo(categoryId);
        assertThat(r.category()).isEqualTo(category);
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', nullValues = "NULL", value = {
            "not json",
            "[1,2]",
            "{\"decision\":\"maybe\",\"category_id\":null}",
            "{\"decision\":\"classified\",\"category_id\":\"pizza\"}",
            "{\"decision\":\"classified\",\"category_id\":null}",
            "{\"decision\":\"not_expense\",\"category_id\":\"food\"}",
            "NULL", // ChatModel throws
    })
    void fallsBackToNeedsReview(String reply) throws Exception {
        Classification r = withReply(reply, null).classify("스벅 아아 4500");
        assertThat(r.decision()).isEqualTo("needs_review");
        assertThat(r.categoryId()).isNull();
        assertThat(r.category()).isNull();
    }
}
