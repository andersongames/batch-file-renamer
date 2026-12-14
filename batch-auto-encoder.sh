#!/usr/bin/env sh
### ==============================================================================
### SCRIPT NAME: batch-auto-encoder.sh
### DESCRIPTION: Recursively scans, checks, and encodes video files using FFmpeg.
### AUTHOR: Anderson Games
### ==============================================================================
### Exit immediately if a command exits with a non-zero status - safety guard
set -eu
### ------------------------------------------------------------------------------
### CONSTANTS & CONFIGURATION DEFAULTS
### ------------------------------------------------------------------------------
CONFIG_FILE="config.cfg"
LOG_FILE="log.txt"

DEFAULT_SOURCE_DIR="."
DEFAULT_DESTINATION_DIR="encode-output"
DEFAULT_REPLICATE_SRC_DIR="true"
DEFAULT_EXTENSIONS=""
DEFAULT_RESOLUTION_HEIGHT="720"
DEFAULT_VIDEO_CODEC="libx265"
DEFAULT_VIDEO_CRF="28"
DEFAULT_MAX_THREADS=""
DEFAULT_MAX_ATTEMPTS="3"
DEFAULT_MAX_TOLERANCE="2"
DEFAULT_KEEP_INVALID_FILES="false"
DEFAULT_FORCE_ENCODE_LOWER_RES="false"
DEFAULT_DELETE_SOURCE_ON_SUCCESS="false"
DEFAULT_DELETE_SOURCE_ON_SKIP="false"
DEFAULT_TRANSFER_SKIPPED_LOW_RES="false"
DEFAULT_DRY_RUN="false"

### ------------------------------------------------------------------------------
### LOGGING UTILITIES
### ------------------------------------------------------------------------------
write_log() {
    local prefix="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    printf "[%s] [%s] %s\n" "$timestamp" "$prefix" "$message" >> "$LOG_FILE"
}

log_notice() {
    write_log "NOTICE" "$1"
    printf "[NOTICE] %s\n" "$1"
}

log_dry_run() {
    write_log "DRY-RUN" "$1"
    printf "[DRY-RUN] %s\n" "$1"
}

log_success() {
    write_log "SUCCESS" "$1"
    printf "[SUCCESS] %s\n" "$1"
}

log_skipped_valid() {
    write_log "SKIPPED/VALID" "$1"
    printf "[SKIPPED/VALID] %s\n" "$1"
}

log_error() {
    write_log "ERROR" "$1"
    printf "[ERROR] %s\n" "$1" >&2
}

log_critical() {
    write_log "CRITICAL" "$1"
    printf "[CRITICAL] %s\n" "$1" >&2
    exit 1
}

### ------------------------------------------------------------------------------
### CONFIGURATION MANAGEMENT (Pure-ish side-effect boundaries)
### ------------------------------------------------------------------------------

# Writes a complete configuration file using the default values.
write_config_content() {
    local target_file="$1"
    cat << EOF > "$target_file"
SOURCE_DIR=$DEFAULT_SOURCE_DIR
DESTINATION_DIR=$DEFAULT_DESTINATION_DIR
REPLICATE_SRC_DIR=$DEFAULT_REPLICATE_SRC_DIR
EXTENSIONS=$DEFAULT_EXTENSIONS
RESOLUTION_HEIGHT=$DEFAULT_RESOLUTION_HEIGHT
VIDEO_CODEC=$DEFAULT_VIDEO_CODEC
VIDEO_CRF=$DEFAULT_VIDEO_CRF
MAX_THREADS=$DEFAULT_MAX_THREADS
MAX_ATTEMPTS=$DEFAULT_MAX_ATTEMPTS
MAX_TOLERANCE=$DEFAULT_MAX_TOLERANCE
KEEP_INVALID_FILES=$DEFAULT_KEEP_INVALID_FILES
FORCE_ENCODE_LOWER_RES=$DEFAULT_FORCE_ENCODE_LOWER_RES
DELETE_SOURCE_ON_SUCCESS=$DEFAULT_DELETE_SOURCE_ON_SUCCESS
DELETE_SOURCE_ON_SKIP=$DEFAULT_DELETE_SOURCE_ON_SKIP
TRANSFER_SKIPPED_LOW_RES=$DEFAULT_TRANSFER_SKIPPED_LOW_RES
DRY_RUN=$DEFAULT_DRY_RUN
EOF
}

# Creates the default configuration file and records the event in the log.
generate_default_config() {
    write_config_content "$CONFIG_FILE"
    log_notice "Generated default configuration file: $CONFIG_FILE"
}

# Ensures the configuration file exists before reading or updating keys.
init_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        generate_default_config
    fi
}

# Retrieves and trims the value for a given configuration key.
get_config_value() {
    local key="$1"
    local val
    val=$(grep "^[[:space:]]*$key=" "$CONFIG_FILE" 2>/dev/null | cut -d'=' -f2- | tr -d '\r' | sed 's/^[[:space:]]//;s/[[:space:]]*$//')
    printf "%s" "$val"
}

# Appends a missing key with its default value to the configuration file.
ensure_config_key() {
    local key="$1"
    local default_val="$2"
    if ! grep -q "^[[:space:]]*$key=" "$CONFIG_FILE" 2>/dev/null; then
        printf "%s=%s\n" "$key" "$default_val" >> "$CONFIG_FILE"
        log_notice "Added missing configuration key '$key' with default value."
    fi
}

# Purely checks whether a value is an exact lowercase boolean ("true" or "false").
is_valid_boolean() {
    case "$1" in
        true|false)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Purely normalizes a boolean value, falling back to "false" when invalid.
normalize_boolean_or_false() {
    if is_valid_boolean "$1"; then
        printf "%s" "$1"
    else
        printf "false"
    fi
}

# Purely resolves the default boolean value for a configuration key, falling back to "false".
get_default_boolean_for_key() {
    local key="$1"
    local default_var="DEFAULT_${key}"
    local default_val="false"

    # Safely reads DEFAULT_<KEY> when defined in the current shell environment
    if eval "[ \"\${${default_var}+x}\" = \"x\" ]"; then
        eval "default_val=\"\${${default_var}}\""
    fi

    normalize_boolean_or_false "$default_val"
}

# Reads a boolean configuration key, logs a fallback notice if invalid, and returns a normalized boolean.
get_boolean_config_value() {
    local key="$1"
    local raw_val default_val

    raw_val=$(get_config_value "$key")
    default_val=$(get_default_boolean_for_key "$key")

    if ! is_valid_boolean "$raw_val"; then
        log_notice "Invalid boolean value '$raw_val' for '$key'. Falling back to default '$default_val'."
        printf "%s" "$default_val"
        return 0
    fi

    printf "%s" "$raw_val"
}

# Ensures all required configuration keys exist in the config file.
validate_and_fix_config() {
    init_config
    ensure_config_key "SOURCE_DIR" "$DEFAULT_SOURCE_DIR"
    ensure_config_key "DESTINATION_DIR" "$DEFAULT_DESTINATION_DIR"
    ensure_config_key "REPLICATE_SRC_DIR" "$DEFAULT_REPLICATE_SRC_DIR"
    ensure_config_key "EXTENSIONS" "$DEFAULT_EXTENSIONS"
    ensure_config_key "RESOLUTION_HEIGHT" "$DEFAULT_RESOLUTION_HEIGHT"
    ensure_config_key "VIDEO_CODEC" "$DEFAULT_VIDEO_CODEC"
    ensure_config_key "VIDEO_CRF" "$DEFAULT_VIDEO_CRF"
    ensure_config_key "MAX_THREADS" "$DEFAULT_MAX_THREADS"
    ensure_config_key "MAX_ATTEMPTS" "$DEFAULT_MAX_ATTEMPTS"
    ensure_config_key "MAX_TOLERANCE" "$DEFAULT_MAX_TOLERANCE"
    ensure_config_key "KEEP_INVALID_FILES" "$DEFAULT_KEEP_INVALID_FILES"
    ensure_config_key "FORCE_ENCODE_LOWER_RES" "$DEFAULT_FORCE_ENCODE_LOWER_RES"
    ensure_config_key "DELETE_SOURCE_ON_SUCCESS" "$DEFAULT_DELETE_SOURCE_ON_SUCCESS"
    ensure_config_key "DELETE_SOURCE_ON_SKIP" "$DEFAULT_DELETE_SOURCE_ON_SKIP"
    ensure_config_key "TRANSFER_SKIPPED_LOW_RES" "$DEFAULT_TRANSFER_SKIPPED_LOW_RES"
    ensure_config_key "DRY_RUN" "$DEFAULT_DRY_RUN"
}

### ------------------------------------------------------------------------------
### SYSTEM DEPENDENCIES & METADATA UTILITIES (Pure-ish functions)
### ------------------------------------------------------------------------------
check_dependencies() {
    if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1; then
        log_critical "ffmpeg or ffprobe not installed. Install with package manager (e.g., sudo apt install ffmpeg) and try again."
    fi
    local ffmpeg_ver ffprobe_ver
    ffmpeg_ver=$(ffmpeg -version 2>/dev/null | head -n 1)
    ffprobe_ver=$(ffprobe -version 2>/dev/null | head -n 1)
    log_notice "Dependencies check passed. FFmpeg: $ffmpeg_ver | FFprobe: $ffprobe_ver"
}

get_video_resolution_height() {
    local file="$1"
    ffprobe -v error -select_streams v:0 -show_entries stream=height -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null || echo "0"
}

get_video_duration() {
    local file="$1"
    ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null || echo "0"
}

is_extension_allowed() {
    local ext="$1"
    local extensions_cfg="$2"
    if [ -z "$extensions_cfg" ]; then
        return 0
    fi
    local normalized_ext
    normalized_ext=$(printf "%s" "$ext" | tr '[:upper:]' '[:lower:]')
    local old_ifs="$IFS"
    IFS=','
    for allowed in $extensions_cfg; do
        allowed=$(printf "%s" "$allowed" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | tr '[:upper:]' '[:lower:]')
        if [ "$normalized_ext" = "$allowed" ]; then
            IFS="$old_ifs"
            return 0
        fi
    done
    IFS="$old_ifs"
    return 1
}

# Purely checks whether two resolved file paths point to the exact same location.
is_same_file_path() {
    local path_a="$1"
    local path_b="$2"
    [ "$path_a" = "$path_b" ]
}

# Checks whether a media file exists, is non-empty, has a valid video stream, and has positive duration.
is_media_file_healthy() {
    local file="$1"
    if [ ! -f "$file" ] || [ ! -s "$file" ]; then
        return 1
    fi

    local has_video duration
    has_video=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_type -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null || true)
    duration=$(get_video_duration "$file")

    if [ "$has_video" != "video" ]; then
        return 1
    fi

    if command -v awk >/dev/null 2>&1; then
        LC_NUMERIC=C awk -v d="$duration" 'BEGIN { exit !(d > 0) }' 2>/dev/null || return 1
    elif [ "$duration" = "0" ] || [ -z "$duration" ]; then
        return 1
    fi

    return 0
}

# Evaluates whether an existing destination file matches target height, duration tolerance, and basic media health.
is_destination_file_valid() {
    local src_file="$1"
    local dest_file="$2"
    local expected_height="$3"
    local tolerance="$4"

    if ! is_media_file_healthy "$dest_file"; then
        return 1
    fi

    local dest_height dest_duration src_duration
    dest_height=$(get_video_resolution_height "$dest_file")
    dest_duration=$(get_video_duration "$dest_file")
    src_duration=$(get_video_duration "$src_file")

    if [ "$dest_height" -ne "$expected_height" ]; then
        return 1
    fi

    local dur_diff=0
    if command -v awk >/dev/null 2>&1; then
        dur_diff=$(LC_NUMERIC=C awk -v d1="$dest_duration" -v d2="$src_duration" 'BEGIN { diff = d1 - d2; if (diff < 0) diff = -diff; print diff }')
    fi

    if command -v awk >/dev/null 2>&1; then
        LC_NUMERIC=C awk -v diff="$dur_diff" -v tol="$tolerance" 'BEGIN { exit !(diff <= tol) }' 2>/dev/null || return 1
    elif [ "$(echo "$dur_diff <= $tolerance" | bc 2>/dev/null || echo 1)" -ne 1 ]; then
        return 1
    fi

    return 0
}

# Safely deletes or simulates deleting a source file after destination safety checks pass.
handle_source_deletion() {
    local src_file="$1"
    local dest_file="$2"
    local should_delete="$3"
    local is_dry_run="$4"
    local context_label="$5"

    if [ "$should_delete" != "true" ]; then
        return 0
    fi

    if is_same_file_path "$src_file" "$dest_file"; then
        log_error "Refusing to delete source file \"$src_file\" because source and destination paths are identical."
        return 1
    fi

    if ! is_media_file_healthy "$dest_file"; then
        log_error "Refusing to delete source file \"$src_file\" because destination file \"$dest_file\" is missing or unhealthy."
        return 1
    fi

    if [ "$is_dry_run" = "true" ]; then
        log_dry_run "Would delete source file ($context_label): \"$src_file\""
        return 0
    fi

    rm -f "$src_file"
    log_notice "Deleted source file ($context_label): \"$src_file\""
    return 0
}

# Resolves the destination directory path for a file while respecting REPLICATE_SRC_DIR.
resolve_destination_dir() {
    local base_dest_dir="$1"
    local file_rel_path="$2"
    local should_replicate="$3"

    if [ "$should_replicate" = "true" ]; then
        local sub_dir
        sub_dir=$(dirname "$file_rel_path")
        if [ "$sub_dir" != "." ] && [ -n "$sub_dir" ]; then
            printf "%s/%s" "$base_dest_dir" "$sub_dir"
            return 0
        fi
    fi

    printf "%s" "$base_dest_dir"
}

# Copies or simulates copying a skipped low-resolution source file to its resolution-suffixed destination.
transfer_skipped_low_res_file() {
    local src_file="$1"
    local dest_file="$2"
    local is_dry_run="$3"

    if is_same_file_path "$src_file" "$dest_file"; then
        log_error "Source and destination paths are identical for low-res transfer: \"$src_file\". Skipping."
        return 1
    fi

    if [ "$is_dry_run" = "true" ]; then
        log_dry_run "Would copy low-res file: \"$src_file\" -> \"$dest_file\""
        return 0
    fi

    if ! cp "$src_file" "$dest_file" 2>/dev/null; then
        rm -f "$dest_file" 2>/dev/null || true
        log_error "Failed to copy low-res file: \"$src_file\" -> \"$dest_file\""
        return 1
    fi

    log_notice "Copied low-res file: \"$src_file\" -> \"$dest_file\""
    return 0
}

### ------------------------------------------------------------------------------
### DRIVE & MOUNTPOINT UTILITIES
### ------------------------------------------------------------------------------

# Purely checks whether the current environment appears to be Windows-hosted (WSL or Git Bash).
is_windows_hosted_env() {
    case "$(uname -s 2>/dev/null || true)" in
        MINGW*|MSYS*|CYGWIN*)
            return 0
            ;;
    esac

    if grep -qiE "(microsoft|wsl)" /proc/version 2>/dev/null; then
        return 0
    fi

    return 1
}

# Resolves the nearest existing ancestor directory for a target path.
find_nearest_existing_ancestor() {
    local target_path="$1"
    local current_path="$target_path"

    # Strip trailing slashes except for root "/"
    while [ "$current_path" != "/" ] && [ "${current_path%/}" != "$current_path" ]; do
        current_path="${current_path%/}"
    done

    while [ -n "$current_path" ] && [ ! -e "$current_path" ]; do
        local parent_path
        parent_path=$(dirname "$current_path")
        if [ "$parent_path" = "$current_path" ]; then
            break
        fi
        current_path="$parent_path"
    done

    printf "%s" "${current_path:-.}"
}

# Resolves the target mountpoint associated with a given directory path.
resolve_target_mountpoint() {
    local target_path="$1"

    # Check longest matching mountpoint defined in /etc/fstab first (handles unmounted drives)
    if [ -r /etc/fstab ]; then
        local fstab_match
        fstab_match=$(awk -v target="$target_path" '
            $0 !~ /^[[:space:]]*#/ && NF >= 2 && $2 ~ /^\// {
                mp = $2
                if (target == mp || index(target, mp "/") == 1 || mp == "/") {
                    if (length(mp) > max_len) {
                        max_len = length(mp)
                        best = mp
                    }
                }
            }
            END { print best }
        ' /etc/fstab 2>/dev/null || true)

        if [ -n "$fstab_match" ] && [ "$fstab_match" != "/" ]; then
            printf "%s" "$fstab_match"
            return 0
        fi
    fi

    # Fallback to runtime mount detection on the nearest existing path
    local probe_path
    probe_path=$(find_nearest_existing_ancestor "$target_path")

    if command -v findmnt >/dev/null 2>&1; then
        findmnt -n -o TARGET --target "$probe_path" 2>/dev/null || printf "/"
        return 0
    fi

    df -P "$probe_path" 2>/dev/null | awk 'NR==2 { print $6 }' || printf "/"
}

# Checks whether a given mountpoint path is currently mounted in the OS.
is_mountpoint_active() {
    local mp="$1"

    if [ -z "$mp" ] || [ "$mp" = "/" ]; then
        return 0
    fi

    if command -v mountpoint >/dev/null 2>&1; then
        mountpoint -q "$mp" 2>/dev/null
        return $?
    fi

    if command -v findmnt >/dev/null 2>&1; then
        findmnt -n "$mp" >/dev/null 2>&1
        return $?
    fi

    if [ -r /proc/mounts ]; then
        awk -v target="$mp" '$2 == target { found=1; exit } END { exit !found }' /proc/mounts 2>/dev/null
        return $?
    fi

    [ -d "$mp" ]
}

# Attempts to mount an unmounted mountpoint using available system utilities.
attempt_mount_point() {
    local mp="$1"

    if mount "$mp" >/dev/null 2>&1; then
        return 0
    fi

    if command -v sudo >/dev/null 2>&1 && sudo -n mount "$mp" >/dev/null 2>&1; then
        return 0
    fi

    if command -v udisksctl >/dev/null 2>&1 && [ -r /etc/fstab ]; then
        local dev_spec
        dev_spec=$(awk -v target="$mp" '$0 !~ /^[[:space:]]*#/ && $2 == target { print $1; exit }' /etc/fstab 2>/dev/null || true)
        if [ -n "$dev_spec" ] && udisksctl mount -b "$dev_spec" --no-user-interaction >/dev/null 2>&1; then
            return 0
        fi
    fi

    return 1
}

# Ensures the drive backing a directory is mounted and accessible.
# Mode: "startup" logs both successes and failures; "operation" logs failures only.
ensure_drive_mounted() {
    local dir_label="$1"
    local dir_path="$2"
    local check_mode="$3"

    # Relative paths reside in the current working directory's already-mounted filesystem
    case "$dir_path" in
        /*) ;;
        *)
            if [ "$check_mode" = "startup" ]; then
                log_notice "Drive check passed for $dir_label ('$dir_path'): relative path on active filesystem."
            fi
            return 0
            ;;
    esac

    local mount_target
    mount_target=$(resolve_target_mountpoint "$dir_path")

    if is_mountpoint_active "$mount_target"; then
        if [ "$check_mode" = "startup" ]; then
            log_notice "Drive check passed for $dir_label ('$dir_path'): mountpoint '$mount_target' is already mounted."
        fi
        return 0
    fi

    # Drive is not mounted; attempt automatic mount
    if attempt_mount_point "$mount_target"; then
        log_notice "Mounted drive for $dir_label ('$dir_path') at mountpoint '$mount_target'."
        return 0
    fi

    # Mount command failed (e.g., missing permissions, no fstab entry, or WSL/Git Bash virtual mount)
    log_error "Automatic mount attempt failed for $dir_label ('$dir_path') at mountpoint '$mount_target' (check permissions or /etc/fstab)."

    # Verify whether the path is still accessible in the filesystem despite mount failure
    local check_ancestor
    check_ancestor=$(find_nearest_existing_ancestor "$dir_path")

    if [ -d "$dir_path" ] && [ -r "$dir_path" ]; then
        log_notice "Proceeding for $dir_label ('$dir_path'): directory is accessible even though mount command failed."
        return 0
    fi

    if [ "$dir_label" = "DESTINATION_DIR" ] && [ "$check_ancestor" != "/" ] && [ -d "$check_ancestor" ] && [ -w "$check_ancestor" ]; then
        if is_windows_hosted_env || is_mountpoint_active "$check_ancestor"; then
            log_notice "Proceeding for $dir_label ('$dir_path'): parent path '$check_ancestor' is writable."
            return 0
        fi
    fi

    log_critical "Drive for $dir_label ('$dir_path') is not mounted and cannot be accessed (mountpoint: '$mount_target'). Mount the drive manually or check permissions."
}

### ------------------------------------------------------------------------------
### MAIN EXECUTION FLOW
### ------------------------------------------------------------------------------
main() {
    touch "$LOG_FILE"
    log_notice "Session started."

    validate_and_fix_config
    check_dependencies

    local src_dir dest_dir replicate_src ext_filter target_height codec crf max_threads max_attempts max_tolerance keep_invalid dry_run
    src_dir=$(get_config_value "SOURCE_DIR")
    dest_dir=$(get_config_value "DESTINATION_DIR")
    replicate_src=$(get_boolean_config_value "REPLICATE_SRC_DIR")
    ext_filter=$(get_config_value "EXTENSIONS")
    target_height=$(get_config_value "RESOLUTION_HEIGHT")
    codec=$(get_config_value "VIDEO_CODEC")
    crf=$(get_config_value "VIDEO_CRF")
    max_threads=$(get_config_value "MAX_THREADS")
    max_attempts=$(get_config_value "MAX_ATTEMPTS")
    max_tolerance=$(get_config_value "MAX_TOLERANCE")
    keep_invalid=$(get_boolean_config_value "KEEP_INVALID_FILES")
    force_lower_res=$(get_boolean_config_value "FORCE_ENCODE_LOWER_RES")
    delete_on_success=$(get_boolean_config_value "DELETE_SOURCE_ON_SUCCESS")
    delete_on_skip=$(get_boolean_config_value "DELETE_SOURCE_ON_SKIP")
    transfer_low_res=$(get_boolean_config_value "TRANSFER_SKIPPED_LOW_RES")
    dry_run=$(get_boolean_config_value "DRY_RUN")

    # Verify and mount source and destination drives before directory validation
    ensure_drive_mounted "SOURCE_DIR" "$src_dir" "startup"
    ensure_drive_mounted "DESTINATION_DIR" "$dest_dir" "startup"

    if [ ! -d "$src_dir" ]; then
        log_critical "Source directory '$src_dir' does not exist or is not a directory."
    fi

    if [ ! -d "$dest_dir" ]; then
        mkdir -p "$dest_dir"
        log_notice "Created destination directory: $dest_dir"
    fi

    # Validate codec and CRF fallback
    case "$codec" in
        libx264|libx265|libsvtav1) ;;
        *)
            log_notice "Invalid VIDEO_CODEC '$codec'. Falling back to default 'libx265'."
            codec="libx265"
            ;;
    esac

    case "$crf" in
        *[!0-9]*)
            log_notice "Invalid VIDEO_CRF '$crf'. Falling back to default '28'."
            crf="28"
            ;;
        *)
            if [ "$crf" -lt 0 ] || [ "$crf" -gt 51 ]; then
                log_notice "Invalid VIDEO_CRF '$crf' out of range [0-51]. Falling back to default '28'."
                crf="28"
            fi
            ;;
    esac

    log_notice "Scanning directory: $src_dir (Target Height: ${target_height}p, Codec: $codec, CRF: $crf, Dry Run: $dry_run)"

    local total_processed=0 total_success=0 total_skipped=0 total_errors=0 total_source_deleted=0 total_low_res_copied=0

    # Normalize destination path for safe pattern matching in find
    local clean_dest_dir="${dest_dir#./}"
    clean_dest_dir="${clean_dest_dir%/}"

    while IFS= read -r file_path; do
        [ -z "$file_path" ] && continue

        # Verify source and destination drives remain mounted before per-file operations (logs failures only)
        ensure_drive_mounted "SOURCE_DIR" "$src_dir" "operation"
        ensure_drive_mounted "DESTINATION_DIR" "$dest_dir" "operation"

        local rel_path=""
        if [ "$replicate_src" = "true" ]; then
            # Compute relative path from src_dir
            rel_path="${file_path#"$src_dir"}"
            rel_path="${rel_path#/}"
        else
            rel_path=$(basename "$file_path")
        fi

        local full_filename
        full_filename=$(basename "$file_path")
        local ext=""
        local base_name=""

        if printf "%s" "$full_filename" | grep -q '\.'; then
            ext="${full_filename##*.}"
            base_name="${full_filename%.*}"
        else
            ext=""
            base_name="$full_filename"
        fi

        if ! is_extension_allowed "$ext" "$ext_filter"; then
            continue
        fi

        # Get source resolution height
        local src_height
        src_height=$(get_video_resolution_height "$file_path")

        local effective_target_height="$target_height"
        local vf_filter=""

        if [ "$src_height" -gt 0 ] && [ "$src_height" -le "$target_height" ]; then
            if [ "$force_lower_res" = "true" ]; then
                log_notice "File \"$full_filename\" has resolution (${src_height}p) <= target (${target_height}p), but FORCE_ENCODE_LOWER_RES is true. Re-encoding without scaling."
                # Maintains the original video resolution (no scaling)
                effective_target_height="$src_height"
                vf_filter=""
            else
                local low_res_dest_dir low_res_dest_filename low_res_target_path
                low_res_dest_dir=$(resolve_destination_dir "$dest_dir" "$rel_path" "$replicate_src")
                low_res_dest_filename="${base_name}-${src_height}p.${ext}"
                low_res_target_path="$low_res_dest_dir/$low_res_dest_filename"

                if [ -f "$low_res_target_path" ]; then
                    if is_destination_file_valid "$file_path" "$low_res_target_path" "$src_height" "$max_tolerance"; then
                        write_log "SKIPPED/LOW-RES" "Skipped file \"$full_filename\": valid destination file \"$low_res_dest_filename\" already exists (${src_height}p)."
                        printf "[SKIPPED/LOW-RES] Skipped file \"%s\": valid destination file \"%s\" already exists (%sp).\n" "$full_filename" "$low_res_dest_filename" "$src_height"
                        total_skipped=$((total_skipped + 1))

                        if [ "$delete_on_skip" = "true" ]; then
                            if handle_source_deletion "$file_path" "$low_res_target_path" "$delete_on_skip" "$dry_run" "low-res valid destination already exists"; then
                                if [ "$dry_run" != "true" ]; then
                                    total_source_deleted=$((total_source_deleted + 1))
                                fi
                            fi
                        fi
                        continue
                    else
                        log_notice "Destination file \"$low_res_dest_filename\" is invalid. Handling invalid file."
                        if [ "$keep_invalid" = "true" ]; then
                            local invalid_low_res_target="$low_res_dest_dir/${base_name}-${src_height}p-INVALID.$ext"
                            if [ "$dry_run" = "true" ]; then
                                log_dry_run "Would rename invalid destination file \"$low_res_dest_filename\" to \"$(basename "$invalid_low_res_target")\""
                            else
                                mv "$low_res_target_path" "$invalid_low_res_target"
                                log_notice "Renamed invalid file to: $(basename "$invalid_low_res_target")"
                            fi
                        else
                            if [ "$dry_run" = "true" ]; then
                                log_dry_run "Would remove invalid destination file: $low_res_dest_filename"
                            else
                                rm -f "$low_res_target_path"
                                log_notice "Removed invalid destination file: $low_res_dest_filename"
                            fi
                        fi
                    fi
                fi

                if [ "$transfer_low_res" = "true" ]; then
                    if [ "$dry_run" != "true" ] && [ ! -d "$low_res_dest_dir" ]; then
                        mkdir -p "$low_res_dest_dir"
                    fi

                    if transfer_skipped_low_res_file "$file_path" "$low_res_target_path" "$dry_run"; then
                        # Increment the counter for both real copies and dry-run estimates
                        total_low_res_copied=$((total_low_res_copied + 1))

                        if [ "$delete_on_skip" = "true" ]; then
                            if handle_source_deletion "$file_path" "$low_res_target_path" "$delete_on_skip" "$dry_run" "after copying low-res file"; then
                                if [ "$dry_run" != "true" ]; then
                                    total_source_deleted=$((total_source_deleted + 1))
                                fi
                            fi
                        fi
                    else
                        total_errors=$((total_errors + 1))
                    fi
                    continue
                fi

                write_log "SKIPPED/LOW-RES" "Skipped file \"$full_filename\": source height (${src_height}p) is less than or equal to target height (${target_height}p)."
                printf "[SKIPPED/LOW-RES] Skipped file \"%s\": source height (%sp) is <= target height (%sp).\n" "$full_filename" "$src_height" "$target_height"
                total_skipped=$((total_skipped + 1))
                continue
            fi
        else
            # Scales down/up to the target height while maintaining the aspect ratio.
            vf_filter="scale=-2:${target_height}"
        fi

        total_processed=$((total_processed + 1))

        local dest_file_dir="$dest_dir"
        if [ "$replicate_src" = "true" ]; then
            local sub_dir
            sub_dir=$(dirname "$rel_path")
            if [ "$sub_dir" != "." ] && [ -n "$sub_dir" ]; then
                dest_file_dir="$dest_dir/$sub_dir"
            fi
        fi

        [ ! -d "$dest_file_dir" ] && mkdir -p "$dest_file_dir"

        # Defines the suffix based on the effective height of the generated file.
        local final_dest_filename="${base_name}-${effective_target_height}p.${ext}"
        local target_file_path="$dest_file_dir/$final_dest_filename"
        local process_file=1

        if [ -f "$target_file_path" ]; then
            if is_destination_file_valid "$file_path" "$target_file_path" "$effective_target_height" "$max_tolerance"; then
                log_skipped_valid "Skipped valid destination file: \"$final_dest_filename\""
                total_skipped=$((total_skipped + 1))
                process_file=0

                # Remove source file when skipped due to an existing valid destination file
                if [ "$delete_on_skip" = "true" ]; then
                    if handle_source_deletion "$file_path" "$target_file_path" "$delete_on_skip" "$dry_run" "valid destination already exists"; then
                        if [ "$dry_run" != "true" ]; then
                            total_source_deleted=$((total_source_deleted + 1))
                        fi
                    fi
                fi
            else
                log_notice "Destination file \"$final_dest_filename\" is invalid. Handling invalid file."
                if [ "$keep_invalid" = "true" ]; then
                    local invalid_target="$dest_file_dir/${base_name}-${effective_target_height}p-INVALID.$ext"
                    mv "$target_file_path" "$invalid_target"
                    log_notice "Renamed invalid file to: $(basename "$invalid_target")"
                else
                    rm -f "$target_file_path"
                    log_notice "Removed invalid destination file: $final_dest_filename"
                fi
            fi
        fi

        if [ "$process_file" -eq 1 ]; then
            local final_dest_path="$dest_file_dir/$final_dest_filename"

            if [ "$file_path" = "$final_dest_path" ]; then
                log_error "Source and destination paths are identical for \"$full_filename\". Skipping to prevent data loss."
                total_errors=$((total_errors + 1))
                continue
            fi

            if [ "$dry_run" = "true" ]; then
                log_dry_run "\"$file_path\" -> \"$final_dest_path\" (Effective Height: ${effective_target_height}p, Codec: $codec)"
                total_success=$((total_success + 1))
            else
                check_dependencies
                local attempt=1
                local success=0

                while [ "$attempt" -le "$max_attempts" ]; do
                    log_notice "Encoding attempt $attempt of $max_attempts for: \"$full_filename\""
                    
                    local thread_arg=""
                    if [ -n "$max_threads" ]; then
                        thread_arg="-threads $max_threads"
                    fi

                    printf "[PROCESSING...] %s. Do not close the window. Press Ctrl + C to terminate the process.\n" "$final_dest_filename"

                    local ffmpeg_cmd="ffmpeg -y -i \"$file_path\""
                    if [ -n "$vf_filter" ]; then
                        ffmpeg_cmd="$ffmpeg_cmd -vf \"$vf_filter\""
                    fi
                    ffmpeg_cmd="$ffmpeg_cmd -c:v \"$codec\" -crf \"$crf\" $thread_arg -map 0 \"$final_dest_path\""

                    if eval "$ffmpeg_cmd < /dev/null > /dev/null 2>&1"; then
                        success=1
                        break
                    else
                        if [ ! -f "$final_dest_path" ] || [ ! -s "$final_dest_path" ]; then
                            log_error "Disk space insufficient or file creation failed for \"$full_filename\". Cleaning up and exiting."
                        fi
                        rm -f "$final_dest_path"
                        attempt=$((attempt + 1))
                    fi
                done

                if [ "$success" -eq 1 ]; then
                    log_success "Successfully encoded: \"$full_filename\" -> \"$final_dest_filename\""
                    total_success=$((total_success + 1))

                    # Remove source file immediately after successful encoding
                    if [ "$delete_on_success" = "true" ]; then
                        if handle_source_deletion "$file_path" "$final_dest_path" "$delete_on_success" "$dry_run" "after successful encode"; then
                            total_source_deleted=$((total_source_deleted + 1))
                        fi
                    fi
                else
                    log_error "Failed to encode \"$full_filename\" after $max_attempts attempts."
                    rm -f "$final_dest_path"
                    total_errors=$((total_errors + 1))
                fi
            fi
        fi

    done <<EOF
$(find "$src_dir" -type f ! -path "./$clean_dest_dir*" ! -path "$clean_dest_dir*" ! -name "$CONFIG_FILE" ! -name "$LOG_FILE")
EOF

    log_notice "Summary -> Total Processed: $total_processed | Success/Simulated: $total_success | Skipped (Valid): $total_skipped | Low-Res Copied: $total_low_res_copied | Source Deleted: $total_source_deleted | Errors: $total_errors"
    log_notice "Session finished."
    printf "================================================================================\n" >> "$LOG_FILE"
    printf "Execution complete. Check %s for details.\n" "$LOG_FILE"
}

main "$@"