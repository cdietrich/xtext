#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GENERATOR_DEPENDENCIES="$ROOT/org.eclipse.xtext.xtext.generator.dependencies"
MWE2_CLASSPATH_FILE="$(mktemp "${TMPDIR:-/tmp}/xtext-mwe2-classpath.XXXXXX")"

cleanup() {
  rm -f "$MWE2_CLASSPATH_FILE"
}
trap cleanup EXIT

WORKFLOWS=(
  "xbase|org.eclipse.xtext.relengutil|src/org/eclipse/xtext/relengutil/GenerateAllXbase.mwe2"
  "examples|org.eclipse.xtext.relengutil|src/org/eclipse/xtext/relengutil/GenerateAllExamples.mwe2"
  "core-tests|org.eclipse.xtext.tests|src/org/eclipse/xtext/GenerateAllTestLanguages.mwe2"
  "extras-tests|org.eclipse.xtext.extras.tests|src/org/eclipse/xtext/GenerateAllTestLanguages.mwe2"
  "common-types-tests|org.eclipse.xtext.common.types.tests|src/org/eclipse/xtext/common/types/xtext/ui/GenerateTypesTestLanguages.mwe2"
  "common-types-eclipse-tests|org.eclipse.xtext.common.types.eclipse.tests|src/org/eclipse/xtext/common/types/xtext/ui/GenerateTypesTestLanguages.mwe2"
  "testlanguages|org.eclipse.xtext.testlanguages|src/org/eclipse/xtext/testlanguages/GenerateTestLanguages.mwe2"
  "xbase-testlanguages|org.eclipse.xtext.xbase.testlanguages|src/org/eclipse/xtext/xbase/testlanguages/GenerateXbaseTestLanguages.mwe2"
  "ide-testlanguages|org.eclipse.xtext.ide.tests|testlang-src/org/eclipse/xtext/ide/tests/testlanguage/GenerateTestLanguage.mwe2"
  "builder-tests|org.eclipse.xtext.builder.tests|src/org/eclipse/xtext/builder/tests/GenerateBuilderTestLanguages.mwe2"
  "builder-standalone-tests|org.eclipse.xtext.builder.standalone.tests|src/org/eclipse/xtext/builder/tests/GenerateBuilderTestLanguages.mwe2"
  "ui-tests|org.eclipse.xtext.ui.tests|src/org/eclipse/xtext/ui/tests/GenerateTestLanguages.mwe2"
  "xtext-ui-tests|org.eclipse.xtext.xtext.ui.tests|src/org/eclipse/xtext/xtext/ui/GenerateTestLanguages.mwe2"
)

usage() {
  echo "Run Xtext's MWE2 language regeneration workflows."
  echo ""
  echo "The reactor must be built first, for example:"
  echo "  ./full-build.sh --no-tests"
  echo ""
  echo "Usage: ./regenerate-mwe2.sh [workflow ...]"
  echo "       ./regenerate-mwe2.sh --list"
  echo ""
  echo "With no workflow arguments, all workflows are run."
}

list_workflows() {
  local entry
  for entry in "${WORKFLOWS[@]}"; do
    echo "${entry%%|*}"
  done
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit
fi

if [[ "${1:-}" == "--list" ]]; then
  list_workflows
  exit
fi

if (( $# > 0 )); then
  for selection in "$@"; do
    found=false
    for entry in "${WORKFLOWS[@]}"; do
      if [[ "$selection" == "${entry%%|*}" ]]; then
        found=true
        break
      fi
    done
    if [[ "$found" == false ]]; then
      echo "Unknown workflow: $selection" >&2
      usage >&2
      exit 1
    fi
  done
fi

if [[ ! -d "$ROOT/org.eclipse.xtext.relengutil/target/classes" ]]; then
  echo "Missing reactor output. Run ./full-build.sh --no-tests first." >&2
  exit 1
fi

cd "$ROOT"
./mvnw -q -f "$GENERATOR_DEPENDENCIES" dependency:build-classpath \
  -DincludeScope=compile \
  "-Dmdep.outputFile=$MWE2_CLASSPATH_FILE"

TARGET_CLASSES="$(find "$ROOT" \( -type d \( \
    -path '*/target/classes' -o \
    -path '*/target/test-classes' \
  \) -print -o \
  -type d -path "$ROOT/org.eclipse.xtext.xtext.ui.examples/projects/*/src" -print \) \
  | sort \
  | awk 'NR > 1 { printf ":" } { printf "%s", $0 }')"
CLASSPATH="$TARGET_CLASSES:$(cat "$MWE2_CLASSPATH_FILE")"
JAVA_ARGS=(
  -Xmx2g
  -Dslf4j.provider=org.slf4j.simple.SimpleServiceProvider
)

for entry in "${WORKFLOWS[@]}"; do
  IFS='|' read -r name project workflow <<< "$entry"

  if (( $# > 0 )); then
    found=false
    for selection in "$@"; do
      if [[ "$selection" == "$name" ]]; then
        found=true
        break
      fi
    done
    if [[ "$found" == false ]]; then
      continue
    fi
  fi

  echo "==> $name"
  cd "$ROOT/$project"
  java "${JAVA_ARGS[@]}" \
    -cp "$CLASSPATH" \
    org.eclipse.emf.mwe2.launch.runtime.Mwe2Launcher \
    "$workflow"
done
