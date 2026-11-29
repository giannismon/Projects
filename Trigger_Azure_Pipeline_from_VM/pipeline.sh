#!/bin/bash
# ====== CONFIG ======
AZDO_PAT="<YOUR_AZURE_DEVOPS_PAT>"
ORG="<YOUR_ORGANIZATION>"
PROJECT="<YOUR_PROJECT>"
PIPELINE_ID="<YOUR_PIPELINE_ID>"
BRANCH="<YOUR_BRANCH>"

echo "Triggering pipeline $PIPELINE_ID on branch $BRANCH..."
# -f: exit non-zero on an HTTP error (401 bad PAT, 404 wrong pipeline id),
# so trigger.sh knows the run did not start.
if ! curl -fsS --max-time 30 -u ":$AZDO_PAT" \
     -X POST \
     -H "Content-Type: application/json" \
     "https://dev.azure.com/$ORG/$PROJECT/_apis/pipelines/$PIPELINE_ID/runs?api-version=7.1" \
     -d '{
           "resources": {
             "repositories": {
               "self": {
                 "refName": "refs/heads/'"$BRANCH"'"
               }
             }
           }
         }'; then
    echo "ERROR: could not trigger pipeline $PIPELINE_ID" >&2
    exit 1
fi
echo ""
echo "Pipeline triggered on $BRANCH!"
