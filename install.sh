#!/data/data/com.termux/files/usr/bin/bash

clear
C_B="\033[38;5;31m"; C_T="\033[38;5;117m"; C_2="\033[38;5;110m"
C_3="\033[38;5;153m"; C_4="\033[38;5;74m"; C_5="\033[38;5;44m"
C_8="\033[38;5;203m"; C_0="\033[38;5;67m"; C_R="\033[0m"

TMP_DIR="${TMPDIR:-$PREFIX/tmp}"
[ ! -d "$TMP_DIR" ] && TMP_DIR="$HOME"
LOG_FILE="$TMP_DIR/st_install.log"
> "$LOG_FILE"
REPO_RAW="https://raw.githubusercontent.com/xueyuedinv/ST/main"

echo -e "\n  ${C_T}🌊 SillyTavern${C_R} ${C_0}::${C_R} ${C_4}Termux 部署向导${C_R}"
echo -e "  ${C_B}──────────────────────────────────────${C_R}"

run_task() {
  local msg="$1" prog="$2"
  shift 2
  "$@" >> "$LOG_FILE" 2>&1 < /dev/null &
  local pid=$!
  local spin=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0 start_t=$(date +%s)
  tput civis 2>/dev/null
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r  ${C_3}${spin[$i]}${C_R} ${C_2}%s${C_R} ${C_0}[%s | %ds]${C_R}   " "$msg" "$prog" "$(( $(date +%s) - start_t ))"
    i=$(( (i+1) % 10 ))
    sleep 0.12
  done
  wait "$pid"
  local ret=$?
  tput cnorm 2>/dev/null
  if [ $ret -eq 0 ]; then
    printf "\r  ${C_5}[✓]${C_R} ${C_2}%s${C_R} ${C_5}[%s]${C_R}          \n" "$msg" "$prog"
  else
    printf "\r  ${C_8}[✗]${C_R} ${C_8}%s 异常 (日志: %s)${C_R}\n" "$msg" "$LOG_FILE"
  fi
  return $ret
}

select_termux_repo() {
  local src_file="$PREFIX/etc/apt/sources.list"
  [ ! -w "$src_file" ] && return 0

  local mirrors=(
    "https://mirrors.tuna.tsinghua.edu.cn/termux/apt/termux-main|清华源 (TUNA)"
    "https://mirrors.bfsu.edu.cn/termux/apt/termux-main|北外源 (BFSU)"
    "https://mirrors.ustc.edu.cn/termux/apt/termux-main|中科大源 (USTC)"
    "https://mirrors.aliyun.com/termux/apt/termux-main|阿里云源 (Aliyun)"
    "https://packages-cf.termux.dev/apt/termux-main|官方全球节点 (CF)"
    "https://packages.termux.dev/apt/termux-main|官方主源 (Termux)"
  )

  for entry in "${mirrors[@]}"; do
    local url="${entry%%|*}"
    local name="${entry##*|}"
    if curl -fsSLI --connect-timeout 3 --max-time 5 "${url}/dists/stable/InRelease" >/dev/null 2>&1; then
      echo "deb ${url} stable main" > "$src_file"
      echo "$name" > "$TMP_DIR/st_apt_node"
      return 0
    fi
  done
  echo "保持默认源" > "$TMP_DIR/st_apt_node"
  return 0
}

check_env() {
  export DEBIAN_FRONTEND=noninteractive
  local missing=()
  for p in curl git nodejs tar procps; do
    command -v "$p" >/dev/null 2>&1 || missing+=("$p")
  done

  if [ ${#missing[@]} -eq 0 ]; then
    echo "组件齐全 (已跳过更新)" > "$TMP_DIR/st_apt_node"
    return 0
  fi

  select_termux_repo
  apt-get update -y -o Acquire::http::Timeout="8" -o Acquire::https::Timeout="8"
  apt-get install -y -o Dpkg::Options::="--force-confold" "${missing[@]}"
}
run_task "探针优选软件源并校准核心组件" "20%" check_env
echo -e "      ${C_0}└─ 环境源: ${C_4}$(cat "$TMP_DIR/st_apt_node" 2>/dev/null || echo 默认源)${C_R}"

select_npm() {
  local npm_mirrors=(
    "https://registry.npmmirror.com|国内镜像源 (npmmirror)"
    "https://mirrors.cloud.tencent.com/npm/|腾讯云源 (Tencent)"
    "https://registry.npmjs.org|官方直连源 (npmjs)"
  )
  for entry in "${npm_mirrors[@]}"; do
    local url="${entry%%|*}"
    local name="${entry##*|}"
    if curl -fsSLI --connect-timeout 3 --max-time 5 "$url" >/dev/null 2>&1; then
      npm config set registry "$url"
      echo "$name" > "$TMP_DIR/st_npm_node"
      return 0
    fi
  done
  npm config set registry https://registry.npmmirror.com
  echo "默认国内源" > "$TMP_DIR/st_npm_node"
}
run_task "探测网络并优选依赖源" "40%" select_npm
echo -e "      ${C_0}└─ 依赖源: ${C_4}$(cat "$TMP_DIR/st_npm_node" 2>/dev/null || echo 默认源)${C_R}"

GIT_URLS=(
  "https://ghfast.top/https://github.com/SillyTavern/SillyTavern.git"
  "https://gh-proxy.com/https://github.com/SillyTavern/SillyTavern.git"
  "https://mirror.ghproxy.com/https://github.com/SillyTavern/SillyTavern.git"
  "https://ghproxy.net/https://github.com/SillyTavern/SillyTavern.git"
  "https://github.com/SillyTavern/SillyTavern.git"
)

ST_TARGET="$HOME/SillyTavern"
[ -d "$ST_TARGET/.git" ] && MODE_STR="增量更新酒馆代码" || MODE_STR="全新拉取酒馆仓库"

deploy_git() {
  for url in "${GIT_URLS[@]}"; do
    local node_name="${url%/https://github.com*}"
    [ "$node_name" = "$url" ] && node_name="GitHub 官方直连"
    if [ -d "$ST_TARGET/.git" ]; then
      cd "$ST_TARGET" || return 1
      local branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
      [ -z "$branch" ] || [ "$branch" = "HEAD" ] && branch="release"
      git remote set-url origin "$url"
      if timeout 25 git -c http.sslVerify=false -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=10 fetch --depth=25 origin "$branch"; then
        git reset --hard FETCH_HEAD
        echo "$node_name" > "$TMP_DIR/st_git_node"
        return 0
      fi
    else
      rm -rf "$ST_TARGET"
      if timeout 45 git -c http.sslVerify=false -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=10 clone --depth=1 "$url" "$ST_TARGET"; then
        echo "$node_name" > "$TMP_DIR/st_git_node"
        return 0
      fi
    fi
  done
  return 1
}

if ! run_task "优选国内外节点并${MODE_STR}" "65%" deploy_git; then
  echo -e "\n  ${C_8}[!] 所有国内外节点均连接超时，请检查网络或切换代理后重试${C_R}"
  echo -e "  ${C_0}最近错误摘要:${C_R}"
  tail -n 3 "$LOG_FILE" 2>/dev/null | sed 's/^/  /'
  exit 1
fi
echo -e "      ${C_0}└─ 命中节点: ${C_4}$(cat "$TMP_DIR/st_git_node" 2>/dev/null || echo 未知节点)${C_R}"

install_deps() {
  cd "$ST_TARGET" || return 1
  npm install --no-audit --no-fund
}
run_task "静默安装核心依赖" "85%" install_deps

fetch_panel() {
  local raw_urls=(
    "https://ghfast.top/${REPO_RAW}/start.sh"
    "https://gh-proxy.com/${REPO_RAW}/start.sh"
    "https://mirror.ghproxy.com/${REPO_RAW}/start.sh"
    "${REPO_RAW}/start.sh"
  )
  for u in "${raw_urls[@]}"; do
    if curl -fsSL --connect-timeout 8 "$u" -o ~/start.sh && grep -q "SillyTavern" ~/start.sh; then
      chmod +x ~/start.sh
      return 0
    fi
  done
  return 1
}

if ! run_task "拉取并配置终端面板" "100%" fetch_panel; then
  echo -e "\n  ${C_8}[!] 终端面板下载失败，请确认仓库中已上传 start.sh${C_R}"
  exit 1
fi

for r in "$PREFIX/etc/bash.bashrc" ~/.bashrc; do
  [ -f "$r" ] && sed -i '/start.sh/d' "$r" 2>/dev/null
done
echo 'bash ~/start.sh' >> "$PREFIX/etc/bash.bashrc"
rm -f ~/install.sh

echo -e "  ${C_B}──────────────────────────────────────${C_R}"
echo -e "  ${C_T}✧ 部署完成，即将进入终端面板${C_R}"
sleep 1
exec bash ~/start.sh
