package com.memobooks.backend.classify;

import java.util.Set;

/** Classifier result. categoryId/category are non-null only when decision is "classified". */
public record Classification(String decision, String categoryId, String category, long latencyMs) {

    public static final Set<String> DECISIONS = Set.of("classified", "needs_review", "not_expense", "out_of_scope");

    static Classification needsReview(long latencyMs) {
        return new Classification("needs_review", null, null, latencyMs);
    }
}
