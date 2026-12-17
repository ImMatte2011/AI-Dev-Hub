FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY fallback_proxy.py .

EXPOSE 8082

CMD ["uvicorn", "fallback_proxy:app", "--host", "0.0.0.0", "--port", "8082"]
