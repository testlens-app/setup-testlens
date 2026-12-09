#!/usr/bin/env bats

load helpers
load node_modules/bats-support/load
load node_modules/bats-assert/load

setup() {
  REAL_HOME="$HOME"
  _common_setup
  GRADLE_HOME="$TEST_TMP/gradle-home"
}

@test "detected via settings.gradle writes the init script" {
  echo "rootProject.name = 'demo'" > settings.gradle
  run "$SCRIPT"
  assert_success
  assert_output --partial "Detected Gradle build"
  assert_file "$HOME/.gradle/init.d/testlens-init.gradle"
}

@test "detected via settings.gradle.kts writes the init script" {
  echo "rootProject.name = \"demo\"" > settings.gradle.kts
  run "$SCRIPT"
  assert_success
  assert_file "$HOME/.gradle/init.d/testlens-init.gradle"
}

@test "detected via GRADLE_USER_HOME with no settings script" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  run "$SCRIPT"
  assert_success
  assert_file "$GRADLE_HOME/init.d/testlens-init.gradle"
}

@test "not triggered when neither settings script nor GRADLE_USER_HOME is present" {
  run "$SCRIPT"
  assert_success
  assert_output --partial "No Gradle or Maven build detected"
  assert_no_file "$HOME/.gradle/init.d/testlens-init.gradle"
}

@test "init script contains the requested instrumentation version" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  export INSTRUMENTATION_VERSION="9.9.9"
  run "$SCRIPT"
  assert_contains "$GRADLE_HOME/init.d/testlens-init.gradle" \
    "app.testlens:junit-platform-instrumentation:9.9.9"
}

@test "init script contains project id" {
  export TESTLENS_PROJECT_ID="octo/demo-repo"
  export GRADLE_USER_HOME="$GRADLE_HOME"
  run "$SCRIPT"
  local init="$GRADLE_HOME/init.d/testlens-init.gradle"
  assert_contains "$init" "'octo/demo-repo'"
}

@test "init script resolves the env properties file at runtime, not a runner-absolute path" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  run "$SCRIPT"
  local init="$GRADLE_HOME/init.d/testlens-init.gradle"
  assert_contains "$init" "new File(dir, '.gradle/testlens-env.properties')"
  assert_not_contains "$init" "$WORKDIR/.gradle/testlens-env.properties"
}

@test "init script reports the build tool and its version on test tasks" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  run "$SCRIPT"
  local init="$GRADLE_HOME/init.d/testlens-init.gradle"
  assert_contains "$init" "task.systemProperty('app.testlens.build-tool.type', 'gradle')"
  assert_contains "$init" "task.systemProperty('app.testlens.build-tool.version', org.gradle.util.GradleVersion.current().version)"
}

@test "log-files switch is included in init script" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  export WRITE_LOG_FILES="true"
  run "$SCRIPT"
  assert_contains "$GRADLE_HOME/init.d/testlens-init.gradle" "equalsIgnoreCase('true')"
}

@test "session timeout is substituted into the init script when set" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  export SESSION_TIMEOUT_SECONDS="30"
  run "$SCRIPT"
  local init="$GRADLE_HOME/init.d/testlens-init.gradle"
  assert_contains "$init" "if (!'30'.empty)"
}

@test "windows backslash GRADLE_USER_HOME is normalized to forward slashes" {
  export RUNNER_OS="Windows"
  export GRADLE_USER_HOME="$WORKDIR\\gradle\\home"
  run "$SCRIPT"
  assert_success
  assert_file "$WORKDIR/gradle/home/init.d/testlens-init.gradle"
}

@test "init script is compatible with the configuration cache" {
  export GRADLE_USER_HOME="$GRADLE_HOME"
  echo "rootProject.name = 'demo'" > settings.gradle
  # no java plugin, so the instrumentation dependency is not added and nothing is downloaded
  echo "tasks.register('test', Test)" > build.gradle
  run "$SCRIPT"
  assert_success
  # version managers such as mise need the real HOME to launch Gradle
  export HOME="$REAL_HOME"
  gradle --version > /dev/null 2>&1 || skip "gradle not available"
  run gradle test --dry-run --configuration-cache --no-daemon
  assert_success
  assert_output --partial "Configuration cache entry stored"
}
