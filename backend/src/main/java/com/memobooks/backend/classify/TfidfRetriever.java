package com.memobooks.backend.classify;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.IntStream;

/** Port of SimpleTfidfRetriever from experiments/category-classification/eval_baseline.py (experiment 3-A). */
class TfidfRetriever {

    record Example(String text, String decision, String categoryId) {}

    private static final Pattern AMOUNT = Pattern.compile("\\d[\\d,]*\\s*(?:만\\s*원|만원|천원|원|만)?");
    private static final Pattern WORD = Pattern.compile("[가-힣a-z]+");

    private final List<Example> rows;
    private final Map<String, Double> idf = new HashMap<>();
    private final List<Map<String, Double>> docVecs = new ArrayList<>();

    TfidfRetriever(List<Example> rows) {
        this.rows = rows;
        List<Map<String, Integer>> tfs = rows.stream().map(r -> termFreq(r.text())).toList();
        Map<String, Integer> df = new HashMap<>();
        tfs.forEach(tf -> tf.keySet().forEach(t -> df.merge(t, 1, Integer::sum)));
        int n = rows.size();
        df.forEach((t, c) -> idf.put(t, Math.log((n + 1.0) / (c + 1.0)) + 1.0));
        tfs.forEach(tf -> docVecs.add(normalize(weigh(tf))));
    }

    int size() {
        return rows.size();
    }

    List<Example> search(String query, int k) {
        Map<String, Double> q = normalize(weigh(termFreq(query)));
        double[] scores = docVecs.stream()
                .mapToDouble(d -> q.entrySet().stream().mapToDouble(e -> e.getValue() * d.getOrDefault(e.getKey(), 0.0)).sum())
                .toArray();
        return IntStream.range(0, rows.size()).boxed()
                .sorted(Comparator.comparingDouble((Integer i) -> scores[i]).reversed())
                .limit(k).map(rows::get).toList();
    }

    private Map<String, Double> weigh(Map<String, Integer> tf) {
        Map<String, Double> v = new HashMap<>();
        tf.forEach((t, c) -> { if (idf.containsKey(t)) v.put(t, c * idf.get(t)); });
        return v;
    }

    private static Map<String, Double> normalize(Map<String, Double> v) {
        double norm = Math.sqrt(v.values().stream().mapToDouble(x -> x * x).sum());
        double d = norm == 0 ? 1.0 : norm;
        Map<String, Double> out = new HashMap<>();
        v.forEach((t, x) -> out.put(t, x / d));
        return out;
    }

    static Map<String, Integer> termFreq(String text) {
        String cleaned = AMOUNT.matcher(text.toLowerCase()).replaceAll(" ");
        List<String> words = new ArrayList<>();
        Matcher m = WORD.matcher(cleaned);
        while (m.find()) words.add(m.group());
        List<String> grams = new ArrayList<>(words);
        String compact = String.join("", words);
        for (int n = 2; n <= 3; n++)
            for (int i = 0; i + n <= compact.length(); i++) grams.add(compact.substring(i, i + n));
        Map<String, Integer> tf = new HashMap<>();
        grams.forEach(g -> tf.merge(g, 1, Integer::sum));
        return tf;
    }
}
