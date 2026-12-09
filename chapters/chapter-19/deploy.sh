#!/usr/bin/env bash

set -o pipefail

application="payments-api"
deployment="payments-api"
container_name="payments-api"
registry="registry.example.com"

rollout_timeout=180
health_attempts=12
health_delay=5

environment=""
version=""
dry_run=0

kube_context=""
namespace=""
health_url=""
image=""
previous_image=""
start_time=""

timestamp() {
    date '+%Y-%m-%dT%H:%M:%S%z'
}

log_info() {
    printf '%s [INFO] %s\n' "$(timestamp)" "$*"
}

log_ok() {
    printf '%s [OK] %s\n' "$(timestamp)" "$*"
}

log_warn() {
    printf '%s [WARN] %s\n' "$(timestamp)" "$*" >&2
}

log_error() {
    printf '%s [ERROR] %s\n' "$(timestamp)" "$*" >&2
}

log_critical() {
    printf '%s [CRITICAL] %s\n' "$(timestamp)" "$*" >&2
}

usage() {
    cat <<'EOF'
Usage:
  deploy.sh --environment ENV --version VERSION [options]

Required:
  -e, --environment ENV
      development | staging | production

  -v, --version VERSION
      Application version and registry image tag

Options:
  -d, --dry-run
      Validate and display the deployment plan
      without changing Kubernetes resources.

  -h, --help
      Show this help.

Examples:
  ./deploy.sh \
      --environment staging \
      --version 7f93a2c

  ./deploy.sh \
      --environment production \
      --version v2.4.1 \
      --dry-run
EOF
}

parse_args() {
    while (( $# > 0 )); do
        case "$1" in
            -e|--environment)
                if (( $# < 2 )) || [[ "$2" == -* ]]; then
                    log_error "$1 requires a value"
                    exit 2
                fi

                environment="$2"
                shift 2
                ;;

            -v|--version)
                if (( $# < 2 )) || [[ "$2" == -* ]]; then
                    log_error "$1 requires a value"
                    exit 2
                fi

                version="$2"
                shift 2
                ;;

            -d|--dry-run)
                dry_run=1
                shift
                ;;

            -h|--help)
                usage
                exit 0
                ;;

            *)
                log_error "Unknown argument: $1"
                usage >&2
                exit 2
                ;;
        esac
    done
}

validate_environment() {
    case "$environment" in
        development|staging|production)
            return 0
            ;;
        "")
            log_error "Environment is required"
            return 1
            ;;
        *)
            log_error "Invalid environment: $environment"
            return 1
            ;;
    esac
}

validate_version() {
    if [[ -z "$version" ]]; then
        log_error "Version is required"
        return 1
    fi

    if [[ ! "$version" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
        log_error "Invalid version format: $version"
        return 1
    fi

    if [[ "$environment" == "production" &&
          "$version" == "latest" ]]
    then
        log_error "Production deployments cannot use 'latest'"
        return 1
    fi
}

configure_environment() {
    case "$environment" in
        development)
            kube_context="dev-cluster"
            namespace="payments-dev"
            health_url="https://dev-payments.example.com/health"
            ;;

        staging)
            kube_context="staging-cluster"
            namespace="payments-staging"
            health_url="https://staging-payments.example.com/health"
            ;;

        production)
            kube_context="production-cluster"
            namespace="payments-production"
            health_url="https://payments.example.com/health"
            ;;
    esac
}

build_image_reference() {
    image="${registry}/${application}:${version}"
}

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        log_error "Required command not found: $command_name"
        return 1
    fi
}

check_dependencies() {
    local command_name

    for command_name in kubectl curl jq date; do
        require_command "$command_name" || return 1
    done
}

validate_production_policy() {
    if [[ "$environment" != "production" ]]; then
        return 0
    fi

    if [[ "$version" == "latest" ]]; then
        log_error "Production requires a release tag other than latest"
        return 1
    fi

    if [[ "$kube_context" != "production-cluster" ]]; then
        log_error "Production context mismatch"
        return 1
    fi

    if [[ "$namespace" != "payments-production" ]]; then
        log_error "Production namespace mismatch"
        return 1
    fi

    return 0
}

verify_kube_context() {
    if ! kubectl config get-contexts "$kube_context" \
        >/dev/null 2>&1
    then
        log_error "Kubernetes context not found: $kube_context"
        return 1
    fi

    log_ok "Kubernetes context found: $kube_context"
}

verify_cluster_access() {
    if ! kubectl \
        --context "$kube_context" \
        --request-timeout=15s \
        get namespace "$namespace" \
        >/dev/null 2>&1
    then
        log_error \
            "Cannot access namespace '$namespace' using context '$kube_context'"
        return 1
    fi

    log_ok "Cluster and namespace access verified"
}

verify_deployment() {
    if ! kubectl \
        --context "$kube_context" \
        --request-timeout=15s \
        -n "$namespace" \
        get deployment "$deployment" \
        >/dev/null 2>&1
    then
        log_error "Deployment not found: $deployment"
        return 1
    fi

    log_ok "Deployment found: $deployment"
}

get_current_image() {
    kubectl --context "$kube_context" --request-timeout=15s \
        -n "$namespace" get deployment "$deployment" -o json |
    jq -er --arg container "$container_name" '
        [.spec.template.spec.containers[]
         | select(.name == $container) | .image]
        | select(length == 1)
        | .[0] | select(type == "string" and length > 0)'
}

capture_current_image() {
    previous_image="$(get_current_image)" || {
        log_error "Could not retrieve current image"
        return 1
    }

    if [[ -z "$previous_image" ||
          "$previous_image" == "null" ]]
    then
        log_error "Could not determine previous image"
        return 1
    fi

    log_info "Current image: $previous_image"
    if [[ "$previous_image" != *@sha256:* &&
          "${previous_image##*/}" != *:* ||
          "$previous_image" == *:latest ]]; then
        log_error "The current image needs a release tag or digest for recovery."
        return 1
    fi
}

print_plan() {
    printf '\n'
    printf '%s\n' '========================================'
    printf '%s\n' 'DEPLOYMENT PLAN'
    printf '%s\n' '========================================'
    printf 'Application:   %s\n' "$application"
    printf 'Environment:   %s\n' "$environment"
    printf 'Version:       %s\n' "$version"
    printf 'Image:         %s\n' "$image"
    printf 'Context:       %s\n' "$kube_context"
    printf 'Namespace:     %s\n' "$namespace"
    printf 'Deployment:    %s\n' "$deployment"
    printf 'Container:     %s\n' "$container_name"
    printf 'Health URL:    %s\n' "$health_url"

    if (( dry_run )); then
        printf 'Mode:          DRY RUN\n'
    else
        printf 'Mode:          EXECUTE\n'
    fi

    printf '%s\n' '========================================'
    printf '\n'
}

deploy_image() {
    log_info "Updating deployment image to $image"

    if ! kubectl \
        --context "$kube_context" \
        --request-timeout=15s \
        -n "$namespace" \
        set image \
        "deployment/$deployment" \
        "${container_name}=${image}"
    then
        log_error "Failed to update deployment image"
        return 1
    fi

    log_ok "Deployment image update accepted"
}

wait_for_rollout() {
    log_info "Waiting for Kubernetes rollout"

    if kubectl \
        --context "$kube_context" \
        "--request-timeout=$((rollout_timeout + 10))s" \
        -n "$namespace" \
        rollout status \
        "deployment/$deployment" \
        "--timeout=${rollout_timeout}s"
    then
        log_ok "Kubernetes rollout completed"
        return 0
    fi

    log_error "Kubernetes rollout failed or timed out"
    return 1
}

check_health_once() {
    local expected_version="$1"
    local response http_status

    response="$(
        curl --disable --silent --show-error --fail \
            --connect-timeout 5 --max-time 10 \
            --write-out '\n%{http_code}' --url "$health_url"
    )" || return 1

    http_status="${response##*$'\n'}"
    if [[ "$http_status" != "200" ]]; then
        log_warn "Health request returned HTTP $http_status"
        return 1
    fi

    if ! jq -es --arg version "$expected_version" '
        length == 1 and
        (.[0] | type == "object" and
          .status == "healthy" and .version == $version)
    ' >/dev/null 2>&1 <<< "${response%$'\n'*}"; then
        log_warn "Health response did not confirm the expected version"
        return 1
    fi
}

wait_for_health() {
    local expected_version="$1"
    local attempt=1

    while (( attempt <= health_attempts )); do
        log_info \
            "Application health check $attempt/$health_attempts"

        if check_health_once "$expected_version"; then
            log_ok \
                "Application health passed for version $expected_version"
            return 0
        fi

        if (( attempt < health_attempts )); then
            sleep "$health_delay"
        fi

        ((attempt++))
    done

    log_error \
        "Application failed health verification for version $expected_version"

    return 1
}

perform_deployment() {
    local current_image

    wait_for_rollout || return 1
    current_image="$(get_current_image)" || return 1
    if [[ "$current_image" != "$image" ]]; then
        log_error "Deployment template does not contain the requested image"
        return 1
    fi

    wait_for_health "$version"
}

rollback_deployment() {
    local current_image

    current_image="$(get_current_image)" || return 1
    if [[ "$current_image" != "$image" || "$image" == "$previous_image" ]]; then
        log_critical "Deployment image changed or no image update was needed"
        return 1
    fi

    log_warn "Restoring the captured image: $previous_image"
    kubectl --context "$kube_context" --request-timeout=15s \
        -n "$namespace" set image "deployment/$deployment" \
        "${container_name}=${previous_image}" || return 1

    wait_for_rollout
}

verify_rollback_image() {
    local current_image

    current_image="$(get_current_image)" || {
        log_critical "Could not inspect image after rollback"
        return 1
    }

    if [[ "$current_image" != "$previous_image" ]]; then
        log_critical \
            "Rollback image mismatch. Expected '$previous_image', found '$current_image'"
        return 1
    fi

    log_ok "Previous image restored: $previous_image"
}

handle_deployment_failure() {
    log_error "Deployment verification failed"

    if ! rollback_deployment; then
        log_critical \
            "Deployment failed and rollback could not be completed"
        return 2
    fi

    if ! verify_rollback_image; then
        log_critical \
            "Restore rollout completed but previous image was not verified"
        return 2
    fi

    log_warn "Deployment failed. Previous image was restored."
    return 1
}

print_summary() {
    local result="$1"
    local end_time
    local duration

    end_time="$(date +%s)"
    duration=$((end_time - start_time))

    printf '\n'
    printf '%s\n' '========================================'
    printf '%s\n' 'DEPLOYMENT SUMMARY'
    printf '%s\n' '========================================'
    printf 'Application:   %s\n' "$application"
    printf 'Environment:   %s\n' "$environment"
    printf 'Version:       %s\n' "$version"
    printf 'Context:       %s\n' "$kube_context"
    printf 'Namespace:     %s\n' "$namespace"
    printf 'Duration:      %d seconds\n' "$duration"
    printf 'Result:        %s\n' "$result"
    printf '%s\n' '========================================'
}

main() {
    start_time="$(date +%s)"

    parse_args "$@"

    validate_environment || return 2
    validate_version || return 2

    configure_environment
    build_image_reference

    check_dependencies || return 2
    validate_production_policy || return 2

    verify_kube_context || return 1
    verify_cluster_access || return 1
    verify_deployment || return 1
    capture_current_image || return 1

    print_plan

    if (( dry_run )); then
        log_ok "Dry run completed. No changes were made."
        print_summary "DRY RUN"
        return 0
    fi

    if [[ "$image" != "$previous_image" ]] && ! deploy_image; then
        log_critical "Image update did not return success. Inspect the target."
        print_summary "UPDATE NOT CONFIRMED"
        return 2
    fi

    if perform_deployment; then
        log_ok "Deployment completed successfully"
        print_summary "SUCCESS"
        return 0
    fi

    if [[ "$image" == "$previous_image" ]]; then
        print_summary "VERIFICATION FAILED"
        return 1
    fi

    local failure_status
    handle_deployment_failure
    failure_status=$?

    if (( failure_status == 2 )); then
        print_summary "CRITICAL FAILURE"
        return 2
    fi

    print_summary "FAILED - PREVIOUS IMAGE RESTORED"
    return 1
}

main "$@"
