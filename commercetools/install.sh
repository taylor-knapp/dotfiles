#!/bin/sh
#
# Install commercetools utilities

# Exit early unless the commercetools Apple ID is signed in on this Mac
if ! sqlite3 -readonly ~/Library/Accounts/Accounts4.sqlite "SELECT ZUSERNAME FROM ZACCOUNT;" | fgrep -q 'taylor.knapp@commercetools.com'; then
  echo "No commercetools account found in ~/Library/Accounts. Exiting." >&2
  exit 1
fi

# Install serenity, if necessary
# https://sd.commercetools.com/getting-started/service-delivery-platform/serenity/kubectl-access/
if ! command -v serenity >/dev/null 2>&1; then
  # Log in to Google Cloud. The token below comes from this login.
  gcloud auth login || exit 1
  # Read the Homebrew artifact token for this command only.
  token=$(gcloud auth print-access-token --project commercetools-platform --lifetime 2m --impersonate-service-account homebrew-artifact-reader@commercetools-platform.iam.gserviceaccount.com) || exit 1
  HOMEBREW_ARTIFACT_REGISTRY_TOKEN=$token brew install commercetools/tap/serenity
fi

# 2. (Optional) Back up your existing kubeconfig
cp ~/.kube/config ~/.kube/config.bak

# 3. Generate your kubeconfig. A browser window opens for Okta login.
serenity kubegen
