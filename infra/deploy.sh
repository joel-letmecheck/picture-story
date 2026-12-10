#!/usr/bin/env bash
# Deploy the Picture Story MVP backend.
# Usage: ./deploy.sh [stack-name] [env]   — defaults: picture-story-mvp dev
set -euo pipefail
cd "$(dirname "$0")"

STACK="${1:-picture-story-mvp}"
ENV="${2:-dev}"
PROFILE="${AWS_PROFILE:-eventpulse-new}"
REGION="${AWS_REGION:-ap-south-1}"

# package the lambda
cd src && zip -qr ../api.zip index.mjs && cd ..

# packaging bucket for cloudformation
PKG_BUCKET="psapp-deploy-${REGION}-$(aws sts get-caller-identity --profile "$PROFILE" --query Account --output text)"
aws s3 mb "s3://$PKG_BUCKET" --profile "$PROFILE" --region "$REGION" 2>/dev/null || true

# admin key (persisted locally so redeploys keep the same key)
KEY_FILE=".admin-key-${ENV}"
[ -f "$KEY_FILE" ] || openssl rand -hex 24 > "$KEY_FILE"
ADMIN_KEY=$(cat "$KEY_FILE")

aws cloudformation package \
  --template-file template.yaml \
  --s3-bucket "$PKG_BUCKET" \
  --output-template-file packaged.yaml \
  --profile "$PROFILE" --region "$REGION"

aws cloudformation deploy \
  --template-file packaged.yaml \
  --stack-name "$STACK" \
  --capabilities CAPABILITY_IAM \
  --parameter-overrides "Environment=$ENV" "AdminKey=$ADMIN_KEY" \
  --profile "$PROFILE" --region "$REGION"

echo
echo "=== outputs ==="
aws cloudformation describe-stacks --stack-name "$STACK" \
  --query 'Stacks[0].Outputs' --output table \
  --profile "$PROFILE" --region "$REGION"
echo "admin key stored in infra/$KEY_FILE"
