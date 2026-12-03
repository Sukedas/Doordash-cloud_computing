# Local stand-in for public.ecr.aws/lambda/python:3.12 (the registry is not reachable from this sandbox).
FROM local/noble:base
ENV LANG=en_US.UTF-8 TZ=:/etc/localtime LAMBDA_TASK_ROOT=/var/task LAMBDA_RUNTIME_DIR=/var/runtime \
    PATH=/var/lang/bin:/usr/local/bin:/usr/bin:/bin DEBIAN_FRONTEND=noninteractive
RUN apt-get update -q && apt-get install -y -q --no-install-recommends python3 && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /var/runtime /var/task
COPY runtime/ /var/runtime/
COPY aws-lambda-rie /usr/local/bin/aws-lambda-rie
COPY lambda-entrypoint.sh /lambda-entrypoint.sh
COPY bootstrap /var/runtime/bootstrap
RUN chmod +x /lambda-entrypoint.sh /var/runtime/bootstrap /usr/local/bin/aws-lambda-rie
WORKDIR /var/task
ENTRYPOINT ["/lambda-entrypoint.sh"]
