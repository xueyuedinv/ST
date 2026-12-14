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
MIRROR_FILE="$HOME/.st_mirrors.txt"

echo -e "\n  ${C_T}🌊 SillyTavern${C_R} ${C_0}::${C_R} ${C_4}Termux 一键部署与自愈向导${C_R}"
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
    printf "\r  ${C_8}[✗]${C_R} ${C_8}%s 异常${C_R}          \n" "$msg"
  fi
  return $ret
}

select_termux_repo() {
  local src_file="$PREFIX/etc/apt/sources.list"
  [ ! -w "$src_file" ] && return 0
  local mirrors=(
    "https://mirrors.tuna.tsinghua.edu.cn/termux/apt/termux-main|清华源"
    "https://mirrors.bfsu.edu.cn/termux/apt/termux-main|北外源"
    "https://mirrors.ustc.edu.cn/termux/apt/termux-main|中科大源"
    "https://mirrors.aliyun.com/termux/apt/termux-main|阿里云源"
    "https://packages-cf.termux.dev/apt/termux-main|官方CF节点"
    "https://packages.termux.dev/apt/termux-main|官方主源"
  )
  for entry in "${mirrors[@]}"; do
    local url="${entry%%|*}" name="${entry##*|}"
    if curl -fsSLI --connect-timeout 3 --max-time 5 "${url}/dists/stable/InRelease" >/dev/null 2>&1; then
      echo "deb ${url} stable main" > "$src_file"
      echo "$name" > "$TMP_DIR/st_apt_node"
      return 0
    fi
  done
  echo "默认源" > "$TMP_DIR/st_apt_node"
}

check_and_heal_env() {
  export DEBIAN_FRONTEND=noninteractive
  local missing=() need_heal=0
  for p in curl git nodejs tar procps; do
    command -v "$p" >/dev/null 2>&1 || missing+=("$p")
  done
  if [ ${#missing[@]} -eq 0 ]; then
    if ! git --version >/dev/null 2>&1 || ! node -v >/dev/null 2>&1 || ! curl --version >/dev/null 2>&1; then
      need_heal=1
    fi
  else
    need_heal=1
  fi
  if [ $need_heal -eq 0 ]; then
    echo "组件健康 (跳过升级)" > "$TMP_DIR/st_apt_node"
    return 0
  fi
  select_termux_repo
  dpkg --configure -a || true
  apt-get update -y -o Acquire::http::Timeout="10" -o Acquire::https::Timeout="10"
  apt-get upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"
  if [ ${#missing[@]} -gt 0 ]; then
    apt-get install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" "${missing[@]}"
  fi
  git --version >/dev/null 2>&1 && node -v >/dev/null 2>&1
}

if ! run_task "深度体检与自动修复底层运行环境" "20%" check_and_heal_env; then
  echo -e "\n  ${C_8}[!] 环境自愈失败，最近错误摘要:${C_R}"
  tail -n 3 "$LOG_FILE" 2>/dev/null | sed 's/^/  /'
  exit 1
fi
echo -e "      ${C_0}└─ 环境状态: ${C_4}$(cat "$TMP_DIR/st_apt_node" 2>/dev/null || echo 默认源)${C_R}"

select_npm() {
  local npm_mirrors=(
    "https://registry.npmmirror.com|国内镜像源"
    "https://mirrors.cloud.tencent.com/npm/|腾讯云源"
    "https://registry.npmjs.org|官方直连源"
  )
  for entry in "${npm_mirrors[@]}"; do
    local url="${entry%%|*}" name="${entry##*|}"
    if curl -fsSLI --connect-timeout 3 --max-time 5 "$url" >/dev/null 2>&1; then
      npm config set registry "$url"
      echo "$name" > "$TMP_DIR/st_npm_node"
      return 0
    fi
  done
  npm config set registry https://registry.npmmirror.com
  echo "国内镜像源" > "$TMP_DIR/st_npm_node"
}
run_task "探测网络并优选依赖源" "35%" select_npm
echo -e "      ${C_0}└─ 依赖源: ${C_4}$(cat "$TMP_DIR/st_npm_node" 2>/dev/null || echo 默认源)${C_R}"

load_mirrors() {
  local raw_candidates=(
    "https://ghfast.top/${REPO_RAW}/mirrors.txt"
    "https://gh-proxy.com/${REPO_RAW}/mirrors.txt"
    "https://mirror.ghproxy.com/${REPO_RAW}/mirrors.txt"
    "${REPO_RAW}/mirrors.txt"
  )
  for u in "${raw_candidates[@]}"; do
    if curl -fsSL --connect-timeout 5 --max-time 8 "$u" -o "$MIRROR_FILE" && grep -qE "http|DIRECT" "$MIRROR_FILE"; then
      return 0
    fi
  done
  cat << 'MEOF' > "$MIRROR_FILE"
https://ghfast.top/
https://gh-proxy.com/
https://gh-proxy.net/
https://ghproxy.net/
https://gh.llkk.cc/
https://gh.ddlc.top/
https://github.moeyy.xyz/
https://mirror.ghproxy.com/
DIRECT
MEOF
}
run_task "同步最新镜像节点列表" "45%" load_mirrors

ST_TARGET="$HOME/SillyTavern"
[ -d "$ST_TARGET/.git" ] && MODE_STR="增量更新酒馆代码" || MODE_STR="全新拉取酒馆仓库"

# 5秒极速探活 Git 协议接口，不通直接秒跳过
probe_git_url() {
  local url="$1"
  curl -fsSL --connect-timeout 3 --max-time 5 "${url}/info/refs?service=git-upload-pack" 2>/dev/null | head -c 64 | grep -q "git-upload-pack"
}

try_git_url() {
  local url="$1" node_name="$2"
  if [ -d "$ST_TARGET/.git" ]; then
    cd "$ST_TARGET" || return 1
    local branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
    [ -z "$branch" ] || [ "$branch" = "HEAD" ] && branch="release"
    git remote set-url origin "$url"
    if timeout 90 git -c http.sslVerify=false -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=25 fetch --depth=25 origin "$branch"; then
      git reset --hard FETCH_HEAD
      echo "$node_name" > "$TMP_DIR/st_git_node"
      return 0
    fi
  else
    rm -rf "$ST_TARGET"
    if timeout 150 git -c http.sslVerify=false -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=25 clone --depth=1 "$url" "$ST_TARGET"; then
      echo "$node_name" > "$TMP_DIR/st_git_node"
      return 0
    fi
  fi
  return 1
}

deploy_git() {
  while IFS= read -r line; do
    line=$(echo "$line" | tr -d '\r' | xargs)
    [ -z "$line" ] || [[ "$line" == \#* ]] && continue
    local url node_name
    if [ "$line" = "DIRECT" ]; then
      url="https://github.com/SillyTavern/SillyTavern.git"
      node_name="GitHub 官方直连"
    else
      local prefix="${line%/}/"
      url="${prefix}https://github.com/SillyTavern/SillyTavern.git"
      node_name="${prefix%/}"
    fi
    # 先探活，通过再克隆
    probe_git_url "$url" || continue
    try_git_url "$url" "$node_name" && return 0
  done < "$MIRROR_FILE"
  return 1
}

if ! run_task "极速探活节点并${MODE_STR}" "65%" deploy_git; then
  echo -e "\n  ${C_8}[!] 内置节点探活全部超时，最近错误摘要:${C_R}"
  tail -n 3 "$LOG_FILE" 2>/dev/null | sed 's/^/  /'
  echo -e "\n  ${C_3}可输入临时镜像前缀 (如 https://xxx/) 或本地代理 (如 http://127.0.0.1:7890)，直接回车退出:${C_R}"
  read -p "  > " custom_in
  if [ -z "$custom_in" ]; then exit 1; fi
  manual_deploy() {
    if [[ "$custom_in" =~ ^http://(127\.0\.0\.1|localhost) ]] || [[ "$custom_in" =~ ^socks5 ]]; then
      export http_proxy="$custom_in" https_proxy="$custom_in"
      try_git_url "https://github.com/SillyTavern/SillyTavern.git" "自定义代理"
    else
      local prefix="${custom_in%/}/"
      try_git_url "${prefix}https://github.com/SillyTavern/SillyTavern.git" "自定义镜像"
    fi
  }
  if ! run_task "使用自定义通道拉取仓库" "65%" manual_deploy; then
    echo -e "  ${C_8}[!] 自定义通道仍然失败，请检查网络后重试${C_R}"
    exit 1
  fi
fi
echo -e "      ${C_0}└─ 命中节点: ${C_4}$(cat "$TMP_DIR/st_git_node" 2>/dev/null || echo 未知节点)${C_R}"

install_deps() {
  cd "$ST_TARGET" || return 1
  npm install --no-audit --no-fund
}
run_task "静默安装核心依赖" "85%" install_deps

fetch_panel() {
  while IFS= read -r line; do
    line=$(echo "$line" | tr -d '\r' | xargs)
    [ -z "$line" ] || [[ "$line" == \#* ]] && continue
    local u
    [ "$line" = "DIRECT" ] && u="${REPO_RAW}/start.sh" || u="${line%/}/${REPO_RAW}/start.sh"
    if curl -fsSL --connect-timeout 5 --max-time 10 "$u" -o ~/start.sh && grep -q "SillyTavern" ~/start.sh; then
      chmod +x ~/start.sh
      return 0
    fi
  done < "$MIRROR_FILE"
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
