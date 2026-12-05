package com.memobooks.backend.classify;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;

import org.junit.jupiter.api.condition.EnabledIf;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

/**
 * End-to-end against real local Ollama (qwen2.5:3b). Skipped when Ollama is not running.
 * Inputs for the three non-classified cases come from eval_independent.jsonl (not in the RAG corpus).
 */
@SpringBootTest
@EnabledIf("ollamaUp")
class ClassifyOllamaIT {

    @Autowired
    CategoryClassifier classifier;

    static boolean ollamaUp() {
        try {
            var res = HttpClient.newHttpClient().send(
                    HttpRequest.newBuilder(URI.create("http://localhost:11434/api/tags")).build(),
                    HttpResponse.BodyHandlers.ofString());
            return res.statusCode() == 200 && res.body().contains("qwen2.5:3b");
        } catch (Exception e) {
            return false;
        }
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "스벅 아아 4500               | classified   | cafe_snack",
            "SSG페이 52000원 결제됨        | needs_review |",
            "이번 주 소비 패턴 요약해줘      | not_expense  |",
            "명절 상여금 60만원 입금됨       | out_of_scope |",
    })
    void classifiesWithRealOllama(String text, String decision, String categoryId) {
        Classification r = classifier.classify(text);
        System.out.printf("%s -> %s%n", text, r);
        assertThat(r.decision()).isEqualTo(decision);
        assertThat(r.categoryId()).isEqualTo(categoryId);
    }
}
