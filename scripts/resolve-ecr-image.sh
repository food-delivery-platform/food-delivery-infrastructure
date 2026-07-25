#!/usr/bin/env bash
set -euo pipefail

image_uri="${1:-}"
service_name="${2:-service}"

if [[ -z "$image_uri" ]]; then
  exit 0
fi

if [[ "$image_uri" == arn:* ]]; then
  echo "::error::${service_name} image URI must be a container image URI, not an ECR ARN" >&2
  exit 1
fi

if [[ "$image_uri" != *".dkr.ecr."*".amazonaws.com/"* ]]; then
  echo "::error::${service_name} image URI must look like an ECR image URI" >&2
  exit 1
fi

if [[ "$image_uri" == *@sha256:* ]]; then
  printf '%s\n' "$image_uri"
  exit 0
fi

registry="${image_uri%%/*}"
repository_and_tag="${image_uri#*/}"
repository="$repository_and_tag"
tag=""

if [[ "$repository_and_tag" == *:* ]]; then
  repository="${repository_and_tag%:*}"
  tag="${repository_and_tag##*:}"
fi

if [[ -z "$repository" || "$repository" == "$registry" ]]; then
  echo "::error::${service_name} image URI must include an ECR repository path" >&2
  exit 1
fi

if [[ -n "$tag" && "$tag" != "latest" ]]; then
  printf '%s\n' "$image_uri"
  exit 0
fi

registry_id="${registry%%.dkr.ecr.*}"
image_digest=$(aws ecr describe-images \
  --registry-id "$registry_id" \
  --repository-name "$repository" \
  --region "$AWS_REGION" \
  --query 'sort_by(imageDetails[?imagePushedAt!=`null`], &imagePushedAt)[-1].imageDigest' \
  --output text)

if [[ -z "$image_digest" || "$image_digest" == "None" ]]; then
  echo "::error::No images found in ECR repository $repository" >&2
  exit 1
fi

printf '%s/%s@%s\n' "$registry" "$repository" "$image_digest"
