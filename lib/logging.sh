# ============= FUNGSI LOGGING =============
log_message() { echo -e "$1" | tee -a "$LOG_FILE" >&2; }
log_success() { echo -e "${GREEN}✅ $1${NC}" | tee -a "$LOG_FILE" >&2; }
log_error() { echo -e "${RED}❌ $1${NC}" | tee -a "$LOG_FILE" >&2; }
log_info() { echo -e "${CYAN}ℹ️ $1${NC}" | tee -a "$LOG_FILE" >&2; }
log_warning() { echo -e "${YELLOW}⚠️ $1${NC}" | tee -a "$LOG_FILE" >&2; }
log_progress() { echo -e "${BLUE}➡️ $1${NC}" | tee -a "$LOG_FILE" >&2; }
log_delete() { echo -e "${PURPLE}🗑️ $1${NC}" | tee -a "$LOG_FILE" "$DELETE_LOG_FILE" >&2; }

# ============= FUNGSI FORMAT WAKTU =============
format_time() {
    local seconds=$1
    local hours=$((seconds / 3600))
    local minutes=$(( (seconds % 3600) / 60 ))
    local secs=$((seconds % 60))
    
    if [ $hours -gt 0 ]; then
        printf "%dh %dm %ds" $hours $minutes $secs
    elif [ $minutes -gt 0 ]; then
        printf "%dm %ds" $minutes $secs
    else
        printf "%ds" $secs
    fi
}

# ============= FUNGSI FORMAT DURASI =============
format_duration() {
    local seconds=$1
    local minutes=$((seconds / 60))
    local remaining_seconds=$((seconds % 60))
    
    if [ $minutes -gt 0 ]; then
        echo "${minutes}m ${remaining_seconds}s"
    else
        echo "${remaining_seconds}s"
    fi
}
