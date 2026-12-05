package com.memobooks.backend.classify;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ClassifyController {

    record ClassifyRequest(String text) {}

    private final CategoryClassifier classifier;
    ClassifyController(CategoryClassifier classifier) {
        this.classifier = classifier;
    }

    @GetMapping("/health")
    Map<String, Object> health() {
        return Map.of("status", "ok", "model", classifier.model(), "rag_docs", classifier.ragDocs());
    }

    @PostMapping("/classify")
    Map<String, Object> classify(@RequestBody ClassifyRequest req) {
        Classification c = classifier.classify(req.text() == null ? "" : req.text());
        var body = new java.util.LinkedHashMap<String, Object>();
        body.put("decision", c.decision());
        body.put("category_id", c.categoryId());
        body.put("category", c.category());
        body.put("latency_ms", c.latencyMs());
        return body;
    }
}
