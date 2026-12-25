#!/usr/bin/env bash

set -euo pipefail

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project)}"

# secrets to create

SECRETS=(
	"db-password"
	"wp-admin-password"
)

# check that a project is configured
if [[ -z "$PROJECT_ID" || "$PROJECT_ID" == "(unset)" ]]; then
  echo "ERROR: No Google Cloud project configured"
  echo "Set PROJECT_ID or run: gcloud config set project YOUR_PROJECT_ID"
  exit 1
fi

echo "Using Google Cloud project: $PROJECT_ID"

#generating secrets if they dont already have a version

for secret in "${SECRETS[@]}"; do
	
	echo "Checking secret: $secret"

	#check whether a versio already exists
	EXISTING_VERSION=$(gcloud secrets versions list "$secret" \
		--project="$PROJECT_ID" \
		--limit=1 \
		--format="value(name)" )
	if [[ -n "$EXISTING_VERSION" ]]; then
		echo "Skip: $secret already has a versions($EXISTING_VERSION)."
		continue
	fi

	#generate random password and store it directly in secret manager
	echo "Creating a new password for: $secret"

	openssl rand -base64 24 | tr -d '\n' | \
		gcloud secrets versions add "$secret" \
		--project="$PROJECT_ID" \
		--data-file=-
	echo "SUCCESS: Password generated and store for $secret"
done

echo "All secrets processed successfully"