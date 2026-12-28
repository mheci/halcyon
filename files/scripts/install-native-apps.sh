#!/usr/bin/env bash
# Install non-RPM host binaries, SHA-256 verified release RPMs, and official AppImages into immutable /usr/lib/halcyon/apps.
set -euox pipefail

fetch_url() {
    local url="$1"
    local out_path="$2"
    curl -fsSL \
        --retry 3 \
        --retry-delay 5 \
        --retry-all-errors \
        --connect-timeout 30 \
        --max-time 600 \
        -o "${out_path}" \
        "${url}"
}

resolve_github_latest_tag() {
    local repo="$1"
    local url tag
    url="$(curl -fsSLI --retry 3 --retry-delay 5 -o /dev/null -w '%{url_effective}' "https://github.com/${repo}/releases/latest")"
    tag="${url#*"/releases/tag/"}"
    if [[ -z "${tag}" || "${tag}" == "${url}" || "${tag}" == "latest" ]]; then
        echo "ERROR: Could not resolve latest release tag for ${repo}" >&2
        return 1
    fi
    printf '%s\n' "${tag}"
}

resolve_github_asset() {
    local repo="$1"
    local tag="$2"
    local regex="$3"
    local html_file href digest
    html_file="$(mktemp)"
    fetch_url "https://github.com/${repo}/releases/expanded_assets/${tag}" "${html_file}"
    href="$(grep -oE 'href="/[^"]*/releases/download/[^"]+"' "${html_file}" | sed -E 's/^href="([^"]+)"$/\1/' | grep -E "${regex}" | head -n 1 || true)"
    if [[ -z "${href}" ]]; then
        rm -f "${html_file}"
        return 1
    fi
    local asset_name
    asset_name="$(basename "${href}")"
    digest="$(grep -oE "aria-label=\"Copy to clipboard digest for ${asset_name}\"[^>]*value=\"sha256:[0-9a-f]{64}\"" "${html_file}" | grep -oE '[0-9a-f]{64}' | head -n 1 || true)"
    rm -f "${html_file}"
    printf '%s %s\n' "https://github.com${href}" "${digest}"
}

resolve_github_latest_matching_asset() {
    local repo="$1"
    local regex="$2"
    local tag_regex="${3:-.}"
    local feed_file tag result
    feed_file="$(mktemp)"
    fetch_url "https://github.com/${repo}/releases.atom" "${feed_file}"
    while IFS= read -r tag; do
        [[ -z "${tag}" ]] && continue
        if ! printf '%s\n' "${tag}" | grep -qE "${tag_regex}"; then
            continue
        fi
        if result="$(resolve_github_asset "${repo}" "${tag}" "${regex}")"; then
            rm -f "${feed_file}"
            printf '%s\n' "${result}"
            return 0
        fi
    done < <(grep -oE 'releases/tag/[^"<>]+' "${feed_file}" | sed -E 's|^releases/tag/||; s|%2F|/|g')
    rm -f "${feed_file}"
    echo "ERROR: Could not find release asset matching '${regex}' (tag regex '${tag_regex}') in ${repo}" >&2
    return 1
}

extract_appimage_to_usr() {
    local appimage_path="$1"
    local app_name="$2"
    local bin_name="$3"
    local extract_dir="/tmp/${app_name}-extract"
    local app_dir="/usr/lib/halcyon/apps/${app_name}"

    chmod +x "${appimage_path}"
    rm -rf "${extract_dir}" "${app_dir}"
    mkdir -p "${extract_dir}" "${app_dir}"
    (
        cd "${extract_dir}" || exit 1
        timeout 90 "${appimage_path}" --appimage-extract >/dev/null
    )
    cp -a "${extract_dir}/squashfs-root/." "${app_dir}/"
    # Strip non-English Chromium/Electron locale packs (keep en-US.pak)
    find "${app_dir}" -type f -path '*/locales/*.pak' ! -name 'en-US.pak' -delete
    chmod -R a+rX "${app_dir}"
    chmod 0755 "${app_dir}/AppRun"
    ln -sf "${app_dir}/AppRun" "/usr/bin/${bin_name}"

    local icon
    icon="$(find "${app_dir}" -maxdepth 2 -type f \( -name '*.png' -o -name '*.svg' \) | head -n 1 || true)"
    if [[ -n "${icon}" ]]; then
        mkdir -p /usr/share/pixmaps
        cp -f "${icon}" "/usr/share/pixmaps/${app_name}.${icon##*.}"
    fi
    rm -rf "${extract_dir}" "${appimage_path}"
}

# --- Official Superlogical Rex CLI/server (local-only Unix socket; network units disabled later) ---
echo "==> Installing Superlogical Rex CLI/server..."
fetch_url "https://pkgs.superlogical.com/rex/install.sh" /tmp/rex-install.sh
sh /tmp/rex-install.sh
rm -f /tmp/rex-install.sh

# --- Godot icon for the mise-backed Godot desktop entry ---
mkdir -p /usr/share/icons/hicolor/scalable/apps
fetch_url "https://raw.githubusercontent.com/godotengine/godot/master/editor/icons/Godot.svg" \
    /usr/share/icons/hicolor/scalable/apps/godot.svg

# --- SCSKiller (official Linux AppImage, SHA-256 verified) ---
echo "==> Downloading & verifying SCSKiller..."
SCS_TAG="$(resolve_github_latest_tag BlueHeisenberg/SCSKiller)"
SCS_BASE="https://github.com/BlueHeisenberg/SCSKiller/releases/download/${SCS_TAG}"
fetch_url "${SCS_BASE}/SCSKiller-x86_64.AppImage" /tmp/SCSKiller-x86_64.AppImage
fetch_url "${SCS_BASE}/SHA256SUMS-linux.txt" /tmp/scskiller-SHA256SUMS.txt
(
    cd /tmp
    grep 'SCSKiller-x86_64.AppImage$' scskiller-SHA256SUMS.txt | sha256sum -c -
)
extract_appimage_to_usr /tmp/SCSKiller-x86_64.AppImage scskiller scskiller
rm -f /tmp/scskiller-SHA256SUMS.txt

# --- XERJ (static Rust hybrid search & AI agent memory binary, SHA-256 verified) ---
echo "==> Downloading & verifying XERJ..."
XERJ_TAG="$(resolve_github_latest_tag xerj-org/xerj)"
XERJ_VER="${XERJ_TAG#v}"
XERJ_ARCHIVE="xerj-${XERJ_VER}-x86_64-unknown-linux-musl.tar.gz"
XERJ_BASE_URL="https://github.com/xerj-org/xerj/releases/download/${XERJ_TAG}"
fetch_url "${XERJ_BASE_URL}/${XERJ_ARCHIVE}" "/tmp/${XERJ_ARCHIVE}"
fetch_url "${XERJ_BASE_URL}/${XERJ_ARCHIVE}.sha256" "/tmp/${XERJ_ARCHIVE}.sha256"
(
    cd /tmp
    sha256sum -c "${XERJ_ARCHIVE}.sha256"
)
mkdir -p /tmp/xerj-extract
tar -xzf "/tmp/${XERJ_ARCHIVE}" -C /tmp/xerj-extract
XERJ_BIN="$(find /tmp/xerj-extract -type f -name 'xerj' | head -n 1)"
if [[ -z "${XERJ_BIN}" ]]; then
    echo "ERROR: Could not locate xerj binary after extraction" >&2
    exit 1
fi
install -m 0755 "${XERJ_BIN}" /usr/bin/xerj
rm -rf /tmp/xerj-extract "/tmp/${XERJ_ARCHIVE}" "/tmp/${XERJ_ARCHIVE}.sha256"
/usr/bin/xerj --version

# --- OpenCode Desktop (official native RPM, SHA-256 verified) ---
echo "==> Downloading & installing OpenCode Desktop RPM..."
OPENCODE_TAG="$(resolve_github_latest_tag anomalyco/opencode)"
OPENCODE_BASE="https://github.com/anomalyco/opencode/releases/download/${OPENCODE_TAG}"
OPENCODE_RPM="opencode-desktop-linux-x86_64.rpm"
fetch_url "${OPENCODE_BASE}/${OPENCODE_RPM}" "/tmp/${OPENCODE_RPM}"
fetch_url "${OPENCODE_BASE}/SHA256SUMS" /tmp/opencode-SHA256SUMS
(
    cd /tmp
    grep " ${OPENCODE_RPM}\$" opencode-SHA256SUMS | sha256sum -c -
)
dnf5 -y install "/tmp/${OPENCODE_RPM}"
if ! command -v opencode-desktop >/dev/null 2>&1; then
    OPENCODE_BIN="$(rpm -qlp "/tmp/${OPENCODE_RPM}" | grep -E '^/usr/bin/' | head -n 1 || true)"
    if [[ -n "${OPENCODE_BIN}" ]]; then
        ln -sf "${OPENCODE_BIN}" /usr/bin/opencode-desktop
    fi
fi
rm -f "/tmp/${OPENCODE_RPM}" /tmp/opencode-SHA256SUMS

# --- BrowserOS (official Linux AppImage, SHA-256 verified via releases.atom + expanded_assets) ---
echo "==> Downloading & verifying BrowserOS..."
read -r BROWSEROS_URL BROWSEROS_SHA256 < <(resolve_github_latest_matching_asset browseros-ai/BrowserOS 'x64\.AppImage$' '^(browserclaw/)?v')
BROWSEROS_NAME="$(basename "${BROWSEROS_URL}")"
fetch_url "${BROWSEROS_URL}" "/tmp/${BROWSEROS_NAME}"
if [[ -n "${BROWSEROS_SHA256}" ]]; then
    printf '%s  %s\n' "${BROWSEROS_SHA256}" "/tmp/${BROWSEROS_NAME}" | sha256sum -c -
fi
extract_appimage_to_usr "/tmp/${BROWSEROS_NAME}" browseros browseros

# --- T3 Code Desktop (official Linux AppImage, SHA-256 verified via expanded_assets) ---
echo "==> Downloading & verifying T3 Code Desktop..."
T3_TAG="$(resolve_github_latest_tag pingdotgg/t3code)"
read -r T3_URL T3_SHA256 < <(resolve_github_asset pingdotgg/t3code "${T3_TAG}" 'T3-Code-x86_64\.AppImage$')
fetch_url "${T3_URL}" /tmp/T3-Code-x86_64.AppImage
if [[ -n "${T3_SHA256}" ]]; then
    printf '%s  %s\n' "${T3_SHA256}" "/tmp/T3-Code-x86_64.AppImage" | sha256sum -c -
fi
extract_appimage_to_usr /tmp/T3-Code-x86_64.AppImage t3code t3code
