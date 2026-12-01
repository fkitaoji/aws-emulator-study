#!/bin/sh
# エミュレーター動作確認: docker compose run --rm --entrypoint sh awscli /scripts/smoke.sh
set -x
aws sts get-caller-identity
# --- S3 ---
aws s3api create-bucket --bucket smoke-bucket
echo hello > /tmp/a.txt
aws s3 cp /tmp/a.txt s3://smoke-bucket/a.txt
aws s3 ls s3://smoke-bucket/
aws s3 presign s3://smoke-bucket/a.txt --expires-in 300
aws s3api put-bucket-cors --bucket smoke-bucket --cors-configuration '{"CORSRules":[{"AllowedOrigins":["http://localhost:3000"],"AllowedMethods":["GET","PUT"],"AllowedHeaders":["*"],"MaxAgeSeconds":3000}]}'
aws s3api get-bucket-cors --bucket smoke-bucket
# --- SQS ---
Q=$(aws sqs create-queue --queue-name smoke-queue --query QueueUrl --output text); echo "$Q"
aws sqs send-message --queue-url "$Q" --message-body '{"counter_id":1}'
time aws sqs receive-message --queue-url "$Q" --wait-time-seconds 5
time aws sqs receive-message --queue-url "$Q" --wait-time-seconds 3
