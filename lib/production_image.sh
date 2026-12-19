# shellcheck shell=bash
# Source before any Docker operation in the image build/smoke tools.
require_isolated_image_runner() {
  [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted &&
     "${RUNNER_OS:-}" == Linux && "${RUNNER_ARCH:-}" == X64 ]] || {
    echo "Build images only on isolated GitHub-hosted Linux amd64 runners" >&2
    return 1
  }
  [[ -z "${DOCKER_HOST:-}" && -z "${DOCKER_CONTEXT:-}" &&
     -z "${DOCKER_TLS_VERIFY:-}" && -z "${DOCKER_CERT_PATH:-}" ]] || {
    echo "Docker host/context overrides are not allowed" >&2
    return 1
  }
}

# Never resolve a workstation's or runner's saved remote Docker context.
docker() {
  command docker --host unix:///var/run/docker.sock "$@"
}

# Only after an intentional docker stop --signal TERM. The server can return
# normally or propagate the requested signal (128 + 15). A kill is a failure.
verify_reader_stop() {
  ruby -rjson -e '
    state = JSON.parse(File.read(ARGV.fetch(0)))
    stopped = state.values_at("Status", "Running", "OOMKilled", "Error") == ["exited", false, false, ""]
    abort "Storage reader did not stop cleanly. See #{ARGV[0]}" unless stopped && [0, 143].include?(state.fetch("ExitCode"))
  ' "$1"
}
