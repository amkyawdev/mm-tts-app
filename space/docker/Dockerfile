FROM python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    NARA_VOICES_DIR=/data/voices \
    NARA_THREADS=2 \
    PORT=7860

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
RUN mkdir -p /data/voices

EXPOSE 7860
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "7860", "--timeout-keep-alive", "75"]
