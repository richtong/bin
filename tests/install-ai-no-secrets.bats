#!/usr/bin/env bats
# install-ai.sh must reference API keys through the environment (.envrc), never as literals.
bats_require_minimum_version 1.5.0

setup() {
	SCRIPT="$BATS_TEST_DIRNAME/../install-ai.sh"
}

@test "install-ai.sh has no literal exaApiKey value" {
	run ! grep -E 'exaApiKey=[0-9a-fA-F-]{16,}' "$SCRIPT"
}

@test "install-ai.sh passes the Exa key via \$EXA_API_KEY" {
	grep -q "exaApiKey=\$EXA_API_KEY" "$SCRIPT"
}

@test "gitleaks finds no secrets in the working tree" {
	command -v gitleaks >/dev/null || skip "gitleaks not installed"
	run gitleaks dir --no-banner --redact "$BATS_TEST_DIRNAME/.."
	[ "$status" -eq 0 ]
}
