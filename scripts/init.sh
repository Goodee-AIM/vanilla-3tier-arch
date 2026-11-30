#!/usr/bin/env bash

# ===============================
# 인증 정보 및 인증서 생성 
# ===============================
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require openssl
require podman
[[ $# -le 1 && ( $# == 0 || ${1:-} == --reuse-existing ) ]] || die 'Usage: init.sh [--reuse-existing]'

legacy_value() {
    local file=$1 key=$2 line
    [[ -f $file ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        if [[ $line == "$key="* ]]; then printf '%s' "${line#*=}"; return; fi
    done < "$file"
}

if [[ ! -e .env ]]; then
    [[ -f .env.example ]] || die 'Missing .env.example'
    read_config .env.example
    reuse=0
    for vol in "${VOLUMES[@]}"; do
        if podman volume exists "$vol"; then reuse=1; fi
    done
    [[ ! -f .local/mysql.env ]] || reuse=1
    if [[ $reuse == 1 && ${1:-} != --reuse-existing ]]; then
        die 'Existing deployment detected. Use init.sh --reuse-existing to import legacy credentials.'
    fi
    if [[ ${1:-} == --reuse-existing ]]; then
        DB_NAME=$(legacy_value .local/mysql.env MYSQL_DATABASE)
        DB_USER=$(legacy_value .local/mysql.env MYSQL_USER)
        DB_PASSWORD=$(legacy_value .local/mysql.env MYSQL_PASSWORD)
        MYSQL_ROOT_PASSWORD=$(legacy_value .local/mysql.env MYSQL_ROOT_PASSWORD)
        PREDICTION_API_TOKEN=$(legacy_value .local/api.env PREDICTION_API_TOKEN)
        [[ -n $DB_NAME && -n $DB_USER && -n $DB_PASSWORD && -n $MYSQL_ROOT_PASSWORD ]] || die 'Legacy MySQL credentials missing; do not reset existing volume.'
        REUSE_EXISTING_VOLUMES=1
    else
        DB_PASSWORD=$(openssl rand -hex 24)
        MYSQL_ROOT_PASSWORD=$(openssl rand -hex 32)
    fi
    [[ ${#PREDICTION_API_TOKEN} -ge 32 ]] || PREDICTION_API_TOKEN=$(openssl rand -hex 32)

    # Write a complete new file without exposing secrets in command arguments.
    tmp=$(mktemp "$ROOT/.env.tmp.XXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        case "${line%%=*}" in
            DB_NAME|DB_USER|DB_PASSWORD|MYSQL_ROOT_PASSWORD|PREDICTION_API_TOKEN|REUSE_EXISTING_VOLUMES)
                key=${line%%=*}; printf '%s=%s\n' "$key" "${!key}" ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < .env.example > "$tmp"
    # Hard link fails if another installation already created .env.
    ln -- "$tmp" .env || die '.env already exists; not overwritten.'
    info '.env generated (credentials hidden)'
else
    info '.env already exists; preserved'
fi
chmod 600 .env
load_config

mkdir -p .local/web-tls
chmod 700 .local .local/web-tls
cert=.local/web-tls/server.crt
key=.local/web-tls/server.key
if [[ ! -e $cert && ! -e $key ]]; then
    openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 365 \
        -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
        -keyout "$key" -out "$cert" >/dev/null 2>&1
    info 'Local HTTPS certificate generated'
elif [[ ! -f $cert || ! -f $key ]]; then
    die 'Incomplete HTTPS certificate pair; restore the missing file.'
else
    info 'Existing HTTPS certificate preserved'
fi
chmod 600 "$key"
openssl x509 -in "$cert" -noout -checkend 0 >/dev/null || die 'Invalid or expired HTTPS certificate.'
[[ $(openssl x509 -in "$cert" -pubkey -noout) == "$(openssl pkey -in "$key" -pubout)" ]] || die 'HTTPS certificate/key mismatch.'
info 'Initialization complete'
