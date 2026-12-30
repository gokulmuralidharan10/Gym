#!/bin/bash
# Prints screenshots into the build log as small base64 JPEGs, so they can be reviewed without downloading artifacts.
set -euo pipefail
for file in "$1"/*.png; do
  name=$(basename "$file" .png)
  sips -s format jpeg -s formatOptions "${3:-60}" --resampleHeight "${2:-1000}" "$file" --out "/tmp/$name.jpg" >/dev/null
  echo "SHOT-BEGIN $name"
  base64 -b 4000 -i "/tmp/$name.jpg"
  echo "SHOT-END"
done
