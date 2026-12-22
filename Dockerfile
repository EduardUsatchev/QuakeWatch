FROM python:3.11-slim

ENV BASEDIR=/app
WORKDIR ${BASEDIR}

RUN apt update && apt install -y curl

COPY app/requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

RUN groupadd --gid 10001 quakeapp && \
    useradd --no-log-init --uid 10001 \
    --gid 10001 --create-home quakeapp
RUN mkdir -p /app/logs && \
    chown quakeapp:quakeapp /app/logs && \
    chmod 750 /app/logs

COPY app/ .
EXPOSE 5000
USER quakeapp

CMD [ "python", "./app.py"]
