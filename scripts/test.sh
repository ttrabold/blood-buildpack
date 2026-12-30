#!/usr/bin/env bash
# scripts/test.sh [BUILDPACK.zip]
# Stages and starts fixtures/hello-web in the cflinuxfs5 image, with the builder and launcher that
# Cloud Foundry itself uses. Needs Docker, Go, git and unzip. Set OFFLINE=1 to stage without a
# network, which needs a zip made with `package.sh --cached`.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts=$PWD/scripts

STACK_IMAGE=${STACK_IMAGE:-cloudfoundry/cflinuxfs5}
LIFECYCLE_REV=3e265382f635494751bec801443eb3e404368694
work=${WORK_DIR:-$PWD/.test}
mkdir -p "$work"

if [ ! -x "$work/lifecycle/launcher" ]; then
  echo "== Building the Cloud Foundry lifecycle"
  rm -rf "$work/lifecycle-src"
  git clone -q https://github.com/cloudfoundry/buildpackapplifecycle "$work/lifecycle-src"
  (
    cd "$work/lifecycle-src"
    git checkout -q "$LIFECYCLE_REV"
    # The lifecycle repository has no go.mod of its own. Ours pins every dependency.
    cp "$scripts/lifecycle"/go.{mod,sum} .
    # "auto" lets Go fetch the version that go.mod asks for when the installed one is older.
    GOTOOLCHAIN=auto CGO_ENABLED=0 go build -o "$work/lifecycle/" ./builder ./launcher
  ) >"$work/lifecycle.log" 2>&1 || { cat "$work/lifecycle.log"; exit 1; }
fi

run=$(mktemp -d "$work/run.XXXXXX")
mkdir -p "$run"/{buildpack,app,out}
if [ -n "${1:-}" ]; then unzip -q "$1" -d "$run/buildpack"; else cp -r bin lib VERSION "$run/buildpack"; fi
cp -r "${APP_DIR:-fixtures/hello-web}/." "$run/app"
if [ -f "$work/cache.tgz" ]; then cp "$work/cache.tgz" "$run/cache.tgz"; fi
chmod -R a+rwX "$run"

args=(--rm -u vcap -v "$run:/run-test" -v "$work/lifecycle:/lifecycle:ro")
# Pass on a proxy and its certificate, if this machine uses them.
if [ -n "${OFFLINE:-}" ]; then
  args+=(--network none)
elif [ -n "${HTTPS_PROXY:-}" ]; then
  args+=(--network host -e HTTPS_PROXY)
fi
if [ -n "${SSL_CERT_FILE:-}" ]; then
  args+=(-v "$SSL_CERT_FILE:/ca.crt:ro" -e SSL_CERT_FILE=/ca.crt -e CURL_CA_BUNDLE=/ca.crt -e GIT_SSL_CAINFO=/ca.crt)
fi
for name in BLOOD_VERSION BLOOD_ENTRY BLOOD_BUILD_FLAGS; do
  if [ -n "${!name:-}" ]; then args+=(-e "$name"); fi
done

echo "== Staging"
docker run "${args[@]}" "$STACK_IMAGE" bash -c '
  set -e
  mkdir -p /tmp/cache /tmp/buildpacks
  if [ -f /run-test/cache.tgz ]; then tar -xzf /run-test/cache.tgz -C /tmp/cache; fi
  # The builder looks for each buildpack under the MD5 of its name.
  cp -r /run-test/buildpack "/tmp/buildpacks/$(echo -n blood | md5sum | cut -d" " -f1)"
  cp -r /run-test/app/. /home/vcap/app
  /lifecycle/builder -buildDir=/home/vcap/app -buildpackOrder=blood -skipDetect=false \
    -outputDroplet=/run-test/out/droplet.tgz -outputMetadata=/run-test/out/result.json \
    -outputBuildArtifactsCache=/run-test/out/cache.tgz'
cp "$run/out/cache.tgz" "$work/cache.tgz"
cat "$run/out/result.json"; echo
ls -lh "$run/out"

[ -z "${STAGE_ONLY:-}" ] || exit 0

echo "== Starting"
docker run --rm -u vcap -v "$run/out:/out:ro" -v "$work/lifecycle:/lifecycle:ro" \
  -e PORT=8099 "$STACK_IMAGE" bash -c '
  set -e
  tar -xzf /out/droplet.tgz -C /home/vcap
  command=$(sed -E "s/.*\"web\":\"([^\"]*)\".*/\1/" /out/result.json)
  cd /home/vcap
  /lifecycle/launcher app "$command" "" &
  pid=$!
  for _ in $(seq 50); do curl -s -o /dev/null localhost:8099/ && break; sleep 0.1; done
  # The address a Cloud Foundry router uses is not localhost.
  got=$(curl -sS "http://$(hostname -i | cut -d" " -f1):8099/hello/tim")
  echo "GET /hello/tim: $got"
  [ "$got" = "hello tim" ]
  [ "$(curl -sS localhost:8099/health)" = ok ]
  app=$(pgrep -f "^./.blood-buildpack/app")
  kill -TERM "$app"
  wait $pid
  echo "stopped cleanly on SIGTERM"'
echo "== Passed"
