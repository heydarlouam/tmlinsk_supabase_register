#!/bin/bash
set -e

NEW_BUCKET="images"
SOURCE_DIR="storage-images"

echo "📤 Uploading files to new project..."

if [ ! -d "$SOURCE_DIR" ]; then
  echo "❌ Directory $SOURCE_DIR not found!"
  exit 1
fi

FILE_COUNT=$(ls -1 "$SOURCE_DIR" | wc -l | tr -d ' ')
echo "📁 Found $FILE_COUNT files to upload"
echo ""

SUCCESS=0
FAILED=0

for file in "$SOURCE_DIR"/*; do
  filename=$(basename "$file")
  ENCODED=$(printf '%s' "$filename" | sed 's/ /%20/g')
  
  case "$filename" in
    *.png) CONTENT_TYPE="image/png" ;;
    *.jpg|*.jpeg) CONTENT_TYPE="image/jpeg" ;;
    *.svg) CONTENT_TYPE="image/svg+xml" ;;
    *.webp) CONTENT_TYPE="image/webp" ;;
    *) CONTENT_TYPE="application/octet-stream" ;;
  esac
  
  HTTP_CODE=$(curl -s -X POST -w "%{http_code}" \
    "https://${NEW_PROJECT_REF}.supabase.co/storage/v1/object/${NEW_BUCKET}/${ENCODED}" \
    -H "apikey: ${NEW_SERVICE_ROLE_KEY}" \
    -H "Authorization: Bearer ${NEW_SERVICE_ROLE_KEY}" \
    -H "Content-Type: ${CONTENT_TYPE}" \
    -H "x-upsert: true" \
    --data-binary "@${file}" \
    -o /dev/null)
  
  if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "201" ]; then
    echo "  ✅ $filename"
    SUCCESS=$((SUCCESS + 1))
  else
    echo "  ❌ $filename (HTTP $HTTP_CODE)"
    FAILED=$((FAILED + 1))
  fi
  
  sleep 0.3
done

echo ""
echo "✅ Uploaded: $SUCCESS"
echo "❌ Failed: $FAILED"