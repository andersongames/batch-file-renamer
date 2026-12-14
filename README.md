# 📁 Batch Conditional File Renamer

A resilient and automated POSIX shell (`sh`) script designed to recursively scan folders and subdirectories to standardize, clean, and format file names on Linux—or on Windows via WSL or Git Bash. It provides case-insensitive extension filtering, bracketed-text removal, targeted word stripping, special-character cleanup, single-digit padding, space-to-underscore conversion, and collision prevention with complete session logging.

---

## 🚀 Features

- **Recursive Scanning:** Automatically scans the target directory and all nested subfolders.
- **Selective Extension Filtering:** Filter specific file extensions (case-insensitive) or process all files when left blank.
- **Bracketed Content Removal (`REMOVE_BRACKETS`):** Removes balanced `[...]` segments (including nested brackets layer by layer without crossing text between separate bracket blocks) while leaving unclosed `[` untouched for downstream rules.
- **Word & Phrase Removal (`REMOVE_WORDS`):** Strips unwanted terms, tags, or web domain branding from file names.
- **Special Character Cleanup (`REMOVE_SPECIAL`):** Optionally removes characters outside alphanumeric values, spaces, hyphens, and underscores.
- **Single-Digit Padding (`ADD_ZERO`):** Converts isolated single digits `1-9` into two-digit formats `01-09` (e.g., `item1` → `item01`) while preserving multi-digit numbers and isolated zeros.
- **Space Normalization:** Trims leading/trailing spaces, collapses multiple consecutive spaces into a single space, and optionally converts spaces to underscores (`REPLACE_SPACE`).
- **Safe Config Initialization:** Automatically generates a default `config.cfg` when missing and exits so you can review settings before processing files, while also adding any missing keys to an existing `config.cfg`.
- **Collision & Mutation Prevention:** Safely skips unchanged files or renaming operations if a file with the target name already exists in the folder.
- **Dry-Run Mode (`DRY_RUN`):** Test your configuration settings by simulating name changes in the terminal and log without modifying actual files.
- **Session Logging:** Generates a detailed `log.txt` preserving previous sessions and tracking initialization notices, skipped files, collisions, errors, and successful renaming operations with timestamps.

---

## ⚙️ Configuration (`config.cfg`)

You **do not** need to edit `file_rename.sh`. When `config.cfg` is missing in the execution directory, the script automatically generates it with default values, notifies you, and exits so you can review it first.

Open `config.cfg` in any text editor to customize your settings:

| Variable | Default Value | Description |
| :--- | :--- | :--- |
| `SOURCE_DIR` | `.` *(Script execution folder)* | The root directory path to scan recursively. |
| `EXTENSIONS` | *Empty (All extensions)* | Comma-separated list of file extensions to process (e.g., `mp4, mkv, avi`). |
| `REMOVE_WORDS` | *Empty* | Comma-separated list of words, tags, or phrases to remove from file names. |
| `REMOVE_SPECIAL` | `true` | Removes special characters outside alphanumeric characters, spaces, `-`, and `_` (`true`/`false`). |
| `REMOVE_BRACKETS` | `false` | Removes text enclosed within balanced `[...]` brackets (`true`/`false`). |
| `REPLACE_SPACE` | `false` | Converts spaces to underscores (`true`/`false`) and collapses multiple underscores. |
| `ADD_ZERO` | `true` | Adds a leading zero to isolated single digits `1-9` (`true`/`false`). |
| `DRY_RUN` | `false` | Simulates the renaming process without making changes (`true`/`false`). |

---

## 📊 Processing Rules & Order

The script isolates the file extension and applies transformations exclusively to the base filename in the following strict order:

1. **Lowercasing:** Converts the base filename to lowercase.
2. **Bracket Removal:** Removes balanced `[...]` segments layer by layer if `REMOVE_BRACKETS=true`.
3. **Word Removal:** Strips all occurrences specified in `REMOVE_WORDS` (case-insensitive).
4. **Special Character Removal:** Strips special characters if `REMOVE_SPECIAL=true`.
5. **Leading Zero Padding:** Pads isolated single digits `1-9` with a leading zero (`01-09`) if `ADD_ZERO=true`.
6. **Space Trimming & Collapsing:** Removes leading/trailing whitespace and collapses multiple consecutive spaces into a single space.
7. **Underscore Replacement:** Converts spaces into underscores and compresses multiple underscores if `REPLACE_SPACE=true`.
8. **Collision Check:** Re-attaches the original unchanged extension and verifies whether the filename is unchanged or already exists before executing.

---

## 📝 How To Use

1. **Download:** Clone or download this repository to your Linux environment (or Windows via WSL or Git Bash).
2. **First Run (Initialization):** Run `sh file_rename.sh` (or `./file_rename.sh` if executable). If `config.cfg` is missing, the script generates default settings pointing to the current directory (`.`), logs the event, instructs you to review the file, and exits without renaming files.
3. **Customize:** Open `config.cfg` to set your target folder (`SOURCE_DIR`), extension filter (`EXTENSIONS`), bracket removal (`REMOVE_BRACKETS`), word removal list (`REMOVE_WORDS`), or enable `DRY_RUN=true` to test safely.
4. **Execution:** Run `sh file_rename.sh` again to process your files.
5. **Monitor:** Review the terminal output or consult `log.txt` for full session details and status summaries.