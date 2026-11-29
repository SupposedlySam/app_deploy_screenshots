#!/usr/bin/env bash
# Checks, then optionally uploads, the store screenshots that
# OutputLayout.fastlane() wrote. The one entry point for every CI: the
# GitHub Action (action.yml) runs it, and so does the Codemagic example in
# the README, so both use the same lanes (fastlane/Fastfile).
#
#   upload.sh --store <ios|android|both> [--fastlane-root <dir>]
#             [--app-identifier <bundle id>] [--ios-version <x.y.z>]
#             [--package-name <package>] [--track <track>] [--upload]
#
# Without --upload it only checks what would be uploaded, offline and with no
# keys. Keys come from the environment, never from arguments, so they stay out
# of process listings and logs:
#   iOS:     APP_STORE_CONNECT_KEY_IDENTIFIER, APP_STORE_CONNECT_ISSUER_ID,
#            APP_STORE_CONNECT_PRIVATE_KEY (the .p8 file's contents)
#   Android: GCLOUD_SERVICE_ACCOUNT_CREDENTIALS (the service account JSON)
#
# fastlane installs into BUNDLE_PATH, or into vendor/bundle beside this
# script when BUNDLE_PATH is unset. Cache that folder between runs.
set -euo pipefail

# Prints the comment above (lines 2-19), to stderr when it answers a mistake.
usage() {
  local code="${1:-64}"
  if ((code == 0)); then
    sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
  else
    sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' >&2
  fi
  exit "$code"
}

fail() {
  echo "upload.sh: $*" >&2
  exit 1
}

store=""
fastlane_root="fastlane"
app_identifier=""
ios_version=""
package_name=""
track="production"
upload=false

while (($#)); do
  case "$1" in
    --store) store="${2-}"; shift 2 ;;
    --fastlane-root) fastlane_root="${2-}"; shift 2 ;;
    --app-identifier) app_identifier="${2-}"; shift 2 ;;
    --ios-version) ios_version="${2-}"; shift 2 ;;
    --package-name) package_name="${2-}"; shift 2 ;;
    --track) track="${2-}"; shift 2 ;;
    --upload) upload=true; shift ;;
    -h | --help) usage 0 ;;
    *) echo "upload.sh: unknown argument: $1" >&2; usage ;;
  esac
done

case "$store" in
  ios) platforms=(ios) ;;
  android) platforms=(android) ;;
  both) platforms=(ios android) ;;
  *) fail "--store must be ios, android or both, not '$store'." ;;
esac

[[ -d "$fastlane_root" ]] ||
  fail "there is no folder at '$fastlane_root' (from $PWD). Pass the root OutputLayout.fastlane() wrote to."
root="$(cd "$fastlane_root" && pwd)"

# Refuse a missing option before anything is uploaded, so 'both' never
# uploads to one store and then stops on the other.
if $upload; then
  for platform in "${platforms[@]}"; do
    case "$platform" in
      ios) [[ -n "$app_identifier" ]] || fail "--app-identifier is required to upload to the App Store." ;;
      android) [[ -n "$package_name" ]] || fail "--package-name is required to upload to Google Play." ;;
    esac
  done
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BUNDLE_GEMFILE="$here/Gemfile"
# Without a path, bundler installs into the system gems, which needs root on
# a stock macOS Ruby and is cached by no CI (reported by Flyby). vendor/bundle
# beside the Gemfile is where the action's setup-ruby caches it.
export BUNDLE_PATH="${BUNDLE_PATH:-$here/vendor/bundle}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}" LANG="${LANG:-en_US.UTF-8}"
export FASTLANE_SKIP_UPDATE_CHECK=1 FASTLANE_HIDE_CHANGELOG=1
bundle check >/dev/null 2>&1 || bundle install --jobs 4 --retry 3

# fastlane finds fastlane/Fastfile from the folder it runs in.
cd "$here"
lane() { bundle exec fastlane "$@"; }

for platform in "${platforms[@]}"; do
  case "$platform" in
    ios) lane ios check path:"$root/screenshots" ;;
    android) lane android check path:"$root/metadata/android" ;;
  esac
done

if ! $upload; then
  echo "Checked only; nothing was uploaded. Pass --upload to upload."
  exit 0
fi

for platform in "${platforms[@]}"; do
  case "$platform" in
    ios) lane ios upload path:"$root/screenshots" app_identifier:"$app_identifier" version:"$ios_version" ;;
    android) lane android upload path:"$root/metadata/android" package_name:"$package_name" track:"$track" ;;
  esac
done
