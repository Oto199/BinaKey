#!/usr/bin/env bash
# Build the web app and publish it to the gh-pages branch (GitHub Pages).
# Run inside the codespace:  bash scripts/publish-web.sh
set -euo pipefail
cd "$(dirname "$0")/../web"
BASE=/BinaKey/ npm run build
cd dist
touch .nojekyll
rm -rf .git
git init -q -b gh-pages
git add -A
git -c user.name="Otar Kantidze" -c user.email="91625542+Oto199@users.noreply.github.com" commit -q -m "Publish web app"
git push -q -f https://github.com/Oto199/BinaKey.git gh-pages
rm -rf .git
echo "Published: https://oto199.github.io/BinaKey/"
