#!/data/data/com.termux/files/usr/bin/bash

clear
C_B="\033[38;5;31m"; C_T="\033[38;5;117m"; C_2="\033[38;5;110m"
C_3="\033[38;5;153m"; C_4="\033[38;5;74m"; C_5="\033[38;5;44m"
C_8="\033[38;5;203m"; C_0="\033[38;5;67m"; C_R="\033[0m"

LOG_FILE="/tmp/st_install.log"
> "$LOG_FILE"
REPO_RAW="https://raw.githubusercontent.com/xueyuedinv/ST/main"

echo -e "${C_B}╭──────────────────────────────────────────────╮${C_R}"
echo -e "${C_B}│     ${C_T}(^._.^) SillyTavern 智能部署与更新向导${C_B}   │${C_R}"
echo -e "${C_B}╰──────────────────────────────────────────────╯${C_R}"

run_task() {
  local msg="$1" prog="$2"
  shift 2
  "$@" >> "$LOG_FILE" 2>&1 &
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

check_env() {
  if command -v pkg >/dev/null 2>&1; then
    for p in curl git nodejs tar procps; do
      command -v "$p" >/dev/null 2>&1 || pkg install -y "$p"
    done
  else
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get upgrade -y -o Dpkg::Options::="--force-confold"
    for p in curl git nodejs tar procps; do
      command -v "$p" >/dev/null 2>&1 || apt-get install -y "$p"
    done
  fi
}
run_task "正在校准运行环境与核心组件" "20%" check_env

select_npm() {
  if curl -fsSL --connect-timeout 4 https://registry.npmmirror.com >/dev/null 2>&1; then
    npm config set registry https://registry.npmmirror.com
    echo "国内镜像源" > /tmp/st_npm_node
  else
    npm config set registry https://registry.npmjs.org
    echo "官方直连源" > /tmp/st_npm_node
  fi
}
run_task "正在探测网络环境并优选依赖源" "40%" select_npm
echo -e "      ${C_0}└─ 已挂载依赖源: ${C_4}$(cat /tmp/st_npm_node 2>/dev/null || echo 默认源)${C_R}"

GIT_URLS=(
  "https://github.com/SillyTavern/SillyTavern.git"
  "https://mirror.ghproxy.com/https://github.com/SillyTavern/SillyTavern.git"
  "https://ghproxy.net/https://github.com/SillyTavern/SillyTavern.git"
  "https://gh-proxy.com/https://github.com/SillyTavern/SillyTavern.git"
  "https://ghfast.top/https://github.com/SillyTavern/SillyTavern.git"
)

ST_TARGET="$HOME/SillyTavern"
[ -d "$ST_TARGET/.git" ] && MODE_STR="增量更新酒馆代码" || MODE_STR="全新拉取酒馆仓库"

deploy_git() {
  for url in "${GIT_URLS[@]}"; do
    local node_name="${url%/https://github.com*}"
    [ "$node_name" = "$url" ] && node_name="GitHub 官方直连"
    if [ -d "$ST_TARGET/.git" ]; then
      cd "$ST_TARGET" || return 1
      local branch
      branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
      [ -z "$branch" ] || [ "$branch" = "HEAD" ] && branch="release"
      git remote set-url origin "$url"
      if timeout 60 git -c http.sslVerify=false fetch --depth=25 origin "$branch"; then
        git reset --hard FETCH_HEAD
        echo "$node_name" > /tmp/st_git_node
        return 0
      fi
    else
      rm -rf "$ST_TARGET"
      if timeout 90 git -c http.sslVerify=false clone --depth=1 "$url" "$ST_TARGET"; then
        echo "$node_name" > /tmp/st_git_node
        return 0
      fi
    fi
  done
  return 1
}

if ! run_task "正在优选国内外节点并${MODE_STR}" "65%" deploy_git; then
  echo -e "\n  ${C_8}[!] 仓库拉取失败，最近错误摘要：${C_R}"
  tail -n 6 "$LOG_FILE" 2>/dev/null | sed 's/^/      /'
  exit 1
fi
echo -e "      ${C_0}└─ 命中节点: ${C_4}$(cat /tmp/st_git_node 2>/dev/null || echo 未知节点)${C_R}"

install_deps() {
  cd "$ST_TARGET" || return 1
  npm install --no-audit --no-fund
}
if ! run_task "正在静默安装核心依赖" "85%" install_deps; then
  echo -e "\n  ${C_8}[!] 依赖安装失败，最近错误摘要：${C_R}"
  tail -n 6 "$LOG_FILE" 2>/dev/null | sed 's/^/      /'
fi

fetch_panel() {
  local raw_urls=(
    "${REPO_RAW}/start.sh"
    "https://mirror.ghproxy.com/${REPO_RAW}/start.sh"
    "https://gh-proxy.com/${REPO_RAW}/start.sh"
    "https://ghfast.top/${REPO_RAW}/start.sh"
  )
  for u in "${raw_urls[@]}"; do
    if curl -fsSL --connect-timeout 10 "$u" -o ~/start.sh && grep -q "SillyTavern" ~/start.sh; then
      chmod +x ~/start.sh
      return 0
    fi
  done
  return 1
}

if ! run_task "正在拉取并配置终端面板" "100%" fetch_panel; then
  echo -e "\n  ${C_8}[!] 终端面板下载失败，请确认仓库中已上传 start.sh${C_R}"
  exit 1
fi

for r in "$PREFIX/etc/bash.bashrc" ~/.bashrc; do
  [ -f "$r" ] && sed -i '/start.sh/d' "$r" 2>/dev/null
done
echo 'bash ~/start.sh' >> "$PREFIX/etc/bash.bashrc"
rm -f ~/install.sh

echo -e "${C_B}──────────────────────────────────────────────${C_R}"
echo -e "  ${C_T}✧ 部署完成，即将进入终端面板${C_R}"
sleep 1
exec bash ~/start.sh
