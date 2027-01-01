# Fastel Server — OpenAI-uyğun yerli server (port 11435)

Mühərrik: **Fastel Engine A** — tandem.cpp v0.8.0 (MIT) əsaslı, llama.cpp 2026-12 bazası.
Server: `D:\Fastel\forks\engine-a-tandem\release\tandem\tandem-server.exe`
Profillər: `profiles.json` (hər model üçün flag-lar + ölçülmüş rəqəmlər).

## İşlətmə
```bat
D:\Fastel\fastel_server\start_fastel.bat                  :: default model (qwen3-30b-a3b), 127.0.0.1:11435
D:\Fastel\fastel_server\start_fastel.bat glm-4.7-flash
D:\Fastel\fastel_server\start_fastel.bat qwen3-next-80b
D:\Fastel\fastel_server\start_fastel.bat gpt-oss-120b
D:\Fastel\fastel_server\start_fastel.bat gemma-4-e2b
D:\Fastel\fastel_server\start_fastel.bat qwen2.5-7b
python D:\Fastel\fastel_server\fastel_server.py list
python D:\Fastel\fastel_server\fastel_server.py status
python D:\Fastel\fastel_server\fastel_server.py stop
```
Log: `D:\Fastel\fastel_server\fastel_server.log` · PID: `fastel_server.pid` (yalnız bu launcher öz serverini dayandırır).

## API (OpenAI-uyğun)
- `GET http://127.0.0.1:11435/health`
- `GET http://127.0.0.1:11435/v1/models`
- `POST http://127.0.0.1:11435/v1/chat/completions` (JSON və ya `"stream": true` SSE)
- `POST http://127.0.0.1:11435/v1/completions`

curl nümunəsi:
```bat
curl http://127.0.0.1:11435/v1/chat/completions -H "Content-Type: application/json" -d "{\"messages\":[{\"role\":\"user\",\"content\":\"Salam\"}],\"max_tokens\":64}"
```

## Open WebUI
- OpenAI bağlantısı: Base URL `http://127.0.0.1:11435/v1`, API key: istənilən (məs. `fastel`).
- Model siyahısı avtomatik gəlir (aktiv modelin fayl adı ilə).
- Open WebUI Docker/başqa cihazdadırsa `--host 0.0.0.0` ilə başlatmaq lazımdır (launcher hazırda 127.0.0.1 saxlayır; sonra əlavə olunacaq).

## Profillər (ilk ölçmələr, AC, 3 median — release tandem-server)
| key | model | tok/s (median) | soyuq TTFT | VRAM pik |
|---|---|---|---|---|
| qwen3-30b-a3b | Qwen3-30B-A3B-Instruct-2507 UD-Q4_K_XL | 42.14 | 4.73 s | 7031 MiB |
| glm-4.7-flash | GLM-4.7-Flash UD-Q4_K_XL | 4.08 | ~14.4 s | 7903 MiB |
| qwen3-next-80b | Qwen3-Next-80B-A3B-Instruct UD-Q2_K_XL | 8.71 | 7.21 s | 7874 MiB |
| gpt-oss-120b | gpt-oss-120b MXFP4 | 1.78 | 24.49 s | 7896 MiB |
| gemma-4-e2b | Gemma 4 E2B-it Q4_K_M (+MTP draft) | 159.03 | 0.86 s | 3224 MiB |
| qwen2.5-7b | Qwen2.5-7B-Instruct Q4_K_M | 35.28 | 0.16 s | 6180 MiB |

Qeyd: rəqəmlər Engine A (tandem.cpp) release binary ilə alınıb; tuning (T01–T06) və Engine B (ik_llama.cpp) müqayisəsindən sonra yenilənəcək.
