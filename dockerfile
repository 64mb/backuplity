FROM alpine:3.22.2

RUN apk --update --no-cache add tzdata bash tar lz4 curl jq dcron minio-client

WORKDIR /backuplity

COPY ./backup.sh ./entrypoint.sh ./
RUN chmod +x ./backup.sh ./entrypoint.sh

ENTRYPOINT [ "/backuplity/entrypoint.sh" ]
