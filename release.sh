#!/bin/bash
# Release the version in lib/clamby/version.rb: test, build, commit, tag, push,
# and publish to RubyGems (OTP from Bitwarden; the gemspec requires MFA).
#
# Usage: ./release.sh ["commit message"]
set -euo pipefail
cd "$(dirname "$0")"

version=$(ruby -Ilib -e 'require "clamby/version"; print Clamby::VERSION')
tag="v$version"
gem_file="clamby-$version.gem"
message="${1:-Release $tag}"

branch=$(git rev-parse --abbrev-ref HEAD)
if [ "$branch" != "master" ]; then
  echo "Releases are made from master (currently on $branch)." >&2
  exit 1
fi

if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  echo "Tag $tag already exists. Bump lib/clamby/version.rb first." >&2
  exit 1
fi

git pull --ff-only

# Needs ClamAV installed and its definitions downloaded (freshclam).
bundle exec rake test

gem build clamby.gemspec

git add -A .
if ! git diff --cached --quiet; then
  git commit -m "$message"
fi
git tag "$tag"

git push
git push origin "$tag"

# Fetch the code right before pushing: it is only valid for ~30 seconds.
otp=$(bw get totp rubygems.org)
gem push "$gem_file" --otp "$otp"

rm -f "$gem_file"
echo "Released clamby $version ($tag)."
