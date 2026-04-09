#!/bin/bash

# --- Setup ---
SOURCE_DIR="/mnt/c/Users/MyUser/IdeaProjects"
TARGET_DIR="$HOME/IdeaProjects/"
VERBOSE=false
SELECTED_PROJECTS=()

# --- Argument Parsing ---
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -v|--verbose) VERBOSE=true ;;
        *) 
			# 1. Check if it's a Windows path (contains a backslash or starts with a drive letter)
            if [[ "$1" == *'\'* ]] || [[ "$1" =~ ^[a-zA-Z]: ]]; then
                # Convert Windows path to Linux path so we can handle it
                CLEAN_PATH=$(wslpath -u "$1")
            else
                CLEAN_PATH="$1"
            fi

            # 2. Extract only the folder name (e.g., "project1")
            PROJ_NAME=$(basename "$CLEAN_PATH")
            SELECTED_PROJECTS+=("$PROJ_NAME")
            ;;
    esac
    shift
done

log() { [ "$VERBOSE" = true ] && echo "$1"; }

log "Starting Path-Corrected Sync..."

# Determine which projects to process
if [ ${#SELECTED_PROJECTS[@]} -eq 0 ]; then
    # No projects specified; get all directories in source
    PROJECT_LIST=$(ls -d "$SOURCE_DIR"/*/ | xargs -n 1 basename)
    log "No projects specified. Syncing all projects in $SOURCE_DIR..."
else
    PROJECT_LIST="${SELECTED_PROJECTS[@]}"
    log "Syncing specific projects: ${PROJECT_LIST[*]}"
fi

for project_name in $PROJECT_LIST; do
	source_path="$SOURCE_DIR/$project_name"
    target_path="$TARGET_DIR/$project_name"
    project_name=$(basename "$source_path")
    
    if [ -d "$source_path/.git" ] && [ -d "$target_path/.git" ]; then
        
        # IMPORTANT: Translate the Linux path to a Windows path for git.exe
        WIN_SOURCE_PATH=$(wslpath -w "$source_path")
        
        # 1. Get Branch via git.exe
        current_branch=$(git.exe -C "$WIN_SOURCE_PATH" rev-parse --abbrev-ref HEAD 2>/dev/null | tr -d '\r')
        
        if [ -z "$current_branch" ]; then
            log "[$project_name]: Could not determine branch. Skipping."
            continue
        fi

        log "[$project_name]: Source is on $current_branch"
		# log "  -> Cleaning target to match source state..."
		# This wipes any uncommitted changes in Project 2 before applying the new state from Project 1
		# git -C "$target_path" reset --hard HEAD >/dev/null 2>&1
		# git -C "$target_path" clean -fd >/dev/null 2>&1

		log "  -> Fetching latest state from Windows..."
        git -C "$target_path" fetch "$source_path" "$current_branch" >/dev/null 2>&1
		
        # 2. Sync Branch in Linux Target (Native git is fine with Linux paths)
		git -C "$target_path" checkout -f "$current_branch" >/dev/null 2>&1
        git -C "$target_path" reset --hard FETCH_HEAD >/dev/null 2>&1

        # 3. Patching
        PATCH_FILE="/tmp/${project_name}.patch"


        # Check for changes using Windows Git
        if ! git.exe -C "$WIN_SOURCE_PATH" diff --quiet; then
            log "  -> Changes detected. Patching..."
            
            # Create patch
            git.exe -C "$WIN_SOURCE_PATH" diff --no-color > "$PATCH_FILE"
            
            if [ -s "$PATCH_FILE" ]; then
                # Apply using Linux Git
                git -C "$target_path" apply --ignore-whitespace "$PATCH_FILE" >/dev/null 2>&1
                log "  -> Patch applied."
            fi
            rm -f "$PATCH_FILE"
        fi
    fi
done
log "Sync complete."
