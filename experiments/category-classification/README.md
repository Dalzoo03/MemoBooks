# Category Classification Experiments

실험 기록은 [EXPERIMENT_LOG.md](EXPERIMENT_LOG.md) 참고.

- `eval_baseline.py`: Ollama 기준선 / RAG 평가 (최고 성능 3-A: 84.9%)
- `eval_mlx.py`, `prepare_mlx_data.py`, `prepare_raft_data.py`: MLX LoRA / RAFT 실험
- `eval_backend.py`: Spring AI 백엔드(`backend/`)에 239건을 돌려 3-A와 동일 성능인지 검증

실제 서비스용 추론 서버는 [`backend/`](../../backend/README.md) (Spring AI) 입니다.
