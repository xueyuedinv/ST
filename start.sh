#!/data/data/com.termux/files/usr/bin/bash

find_st() {
  if [ -d "$HOME/SillyTavern" ]; then echo "$HOME/SillyTavern"
  elif [ -d "$HOME/sillytavern" ]; then echo "$HOME/sillytavern"
  elif [ -d "$HOME/Termux-SillyTavern/SillyTavern" ]; then echo "$HOME/Termux-SillyTavern/SillyTavern"
  else echo "$HOME/SillyTavern"; fi
}

ST_DIR=$(find_st)
MEM_CONF="$HOME/.st_mem_limit"
[ -f "$MEM_CONF" ] && MEM_SIZE=$(cat "$MEM_CONF") || MEM_SIZE="4096"
TMP_DIR="${TMPDIR:-$PREFIX/tmp}"
[ ! -d "$TMP_DIR" ] && TMP_DIR="$HOME"
LOG_FILE="$TMP_DIR/st_runtime.log"

C_B="\033[38;5;31m"; C_T="\033[38;5;117m"; C_1="\033[38;5;81m"
C_2="\033[38;5;110m"; C_3="\033[38;5;153m"; C_4="\033[38;5;74m"
C_5="\033[38;5;44m"; C_6="\033[38;5;39m"; C_8="\033[38;5;203m"
C_0="\033[38;5;67m"; C_R="\033[0m"

run_silent() {
  local msg="$1"
  shift
  "$@" > "$LOG_FILE" 2>&1 &
  local pid=$!
  local spin=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0 start_t=$(date +%s)
  tput civis 2>/dev/null
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r  ${C_3}${spin[$i]}${C_R} ${C_2}%s${C_R} ${C_0}[%ds]${C_R}   " "$msg" "$(( $(date +%s) - start_t ))"
    i=$(( (i+1) % 10 ))
    sleep 0.12
  done
  wait "$pid"
  local ret=$?
  tput cnorm 2>/dev/null
  if [ $ret -eq 0 ]; then
    printf "\r  ${C_5}[✓]${C_R} ${C_2}%s${C_R}              \n" "$msg"
  else
    printf "\r  ${C_8}[✗]${C_R} ${C_8}%s 失败${C_R}          \n" "$msg"
  fi
  return $ret
}

select_npm_silent() {
  if curl -sI --connect-timeout 3 https://registry.npmmirror.com >/dev/null; then
    npm config set registry https://registry.npmmirror.com
  else
    npm config set registry https://registry.npmjs.org
  fi
}

sync_remote() {
  cd "$ST_DIR" || return 1
  BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  [ -z "$BRANCH" ] || [ "$BRANCH" = "HEAD" ] && BRANCH="release"
  URLS=(
    "https://ghfast.top/https://github.com/SillyTavern/SillyTavern.git"
    "https://gh-proxy.com/https://github.com/SillyTavern/SillyTavern.git"
    "https://mirror.ghproxy.com/https://github.com/SillyTavern/SillyTavern.git"
    "https://ghproxy.net/https://github.com/SillyTavern/SillyTavern.git"
    "https://github.com/SillyTavern/SillyTavern.git"
  )
  for url in "${URLS[@]}"; do
    git remote set-url origin "$url"
    if timeout 15 git -c http.sslVerify=false -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=8 fetch --depth=25 origin "$BRANCH" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

clear
echo -e "${C_B}╭──────────────────────────────────────╮${C_R}"
echo -e "${C_B}│        ${C_T}(^._.^)  SillyTavern 终端${C_B}     │${C_R}"
echo -e "${C_B}╰──────────────────────────────────────╯${C_R}"
echo -e "  ${C_1}[1] 启动服务 (当前扩容:${MEM_SIZE}MB)${C_R}✌︎˶╹ꇴ╹˶✌︎"
echo -e "  ${C_2}[2] 检查更新${C_R} ˗ˋˏ ˎˊ˗"
echo -e "  ${C_5}[3] 回退历史版本${C_R}|•'-'•)و✧"
echo -e "  ${C_3}[4] 修复与重装依赖${C_R} ฅ՞• •՞ฅ"
echo -e "  ${C_4}[5] 备份数据包${C_R} ദ്ദി˶•̀֊•́)✧"
echo -e "  ${C_6}[6] 酒馆内存扩容设置${C_R} ✧(≖ ◡ ≖✿)"
echo -e "  ${C_8}[8] 彻底卸载清理${C_R} ˃ ˄ ˂̥̥ "
echo -e "  ${C_0}[0] 退出终端${C_R}₍˄·͈༝·͈˄₎ฅ˒˒回见"
echo -e "${C_B}────────────────────────────────────────${C_R}"
read -p " > 请输入选项 [0-8]: " opt

case "$opt" in
  1)
    echo -e "\n${C_1}正在启动服务 (已挂载 ${MEM_SIZE}MB 内存上限)...${C_R}"
    pkill -f "server.js" 2>/dev/null
    if [ -d "$ST_DIR" ]; then
      cd "$ST_DIR" && NODE_OPTIONS="--max-old-space-size=${MEM_SIZE}" node server.js
    else
      echo -e "\033[31m[!] 未检测到目录：$ST_DIR${C_R}"; read -p "按回车返回..."; exec bash ~/start.sh
    fi ;;
  2)
    echo ""
    cd "$ST_DIR" || exit 1
    if ! run_silent "正在轮询国内外节点并检查版本库" sync_remote; then
      echo -e "\n  ${C_8}[!] 所有镜像源与直连均连接超时，请检查网络或切换代理后重试！${C_R}"
      read -p "  按回车返回..."; exec bash ~/start.sh
    fi
    L_VER=$(node -p "require('./package.json').version" 2>/dev/null)
    L_HASH=$(git rev-parse --short HEAD 2>/dev/null)
    CUR_VER="${L_VER:+v$L_VER }(${L_HASH:-未知})"
    R_VER=$(git show FETCH_HEAD:package.json 2>/dev/null | grep -o '"version": "[^"]*"' | head -n 1 | cut -d'"' -f4)
    R_HASH=$(git rev-parse --short FETCH_HEAD 2>/dev/null)
    REM_VER="${R_VER:+v$R_VER }(${R_HASH:-未知})"
    echo -e "\n  ${C_4}当前本地版本 : ${CUR_VER}${C_R}"
    echo -e "  ${C_3}远程最新版本 : ${REM_VER}${C_R}"
    if [ "$L_HASH" != "$R_HASH" ] && [ -n "$R_HASH" ]; then
      LOGS=$(git log HEAD..FETCH_HEAD --oneline -n 8 2>/dev/null)
      echo -e "\n  ${C_T}【发现新版本！更新日志简报】${C_R}"
      echo -e "${C_2}${LOGS:-  （跨版本更新，包含多项底层提交）}${C_R}\n"
      read -p "  检测到新版本，是否立即拉取更新？(输入 y 确认 / 其他键取消): " confirm_up
      if [ "$confirm_up" = "y" ] || [ "$confirm_up" = "Y" ]; then
        echo ""
        do_update() { git reset --hard FETCH_HEAD && select_npm_silent && npm install --no-audit --no-fund; }
        run_silent "正在同步最新代码并静默校准依赖" do_update
        NEW_VER=$(node -p "require('./package.json').version" 2>/dev/null)
        echo -e "  ${C_5}[✓] 更新完成！当前版本已升至: v${NEW_VER}${C_R}"
      else
        echo -e "  ${C_0}已取消更新。${C_R}"
      fi
    else
      echo -e "\n  ${C_5}[✓] 当前版本已是最新 (${CUR_VER})，无需更新。${C_R}"
    fi
    read -p "  按回车返回..."; exec bash ~/start.sh ;;
  3)
    echo -e "\n  ${C_T}【可回退的最近版本列表】${C_R}"
    cd "$ST_DIR" || exit 1
    commits=()
    while IFS= read -r line; do commits+=("$line"); done < <(git log -n 10 --pretty=format:"%h - %s (%cr)")
    if [ ${#commits[@]} -le 1 ]; then
      run_silent "检测到浅克隆，正在拉取最近历史版本节点" sync_remote
      commits=()
      while IFS= read -r line; do commits+=("$line"); done < <(git log FETCH_HEAD -n 10 --pretty=format:"%h - %s (%cr)")
    fi
    for i in "${!commits[@]}"; do echo -e "  ${C_2}[ $((i+1)) ]${C_R} ${commits[$i]}"; done
    echo -e "  ${C_0}[ 0 ] 取消并返回${C_R}\n"
    read -p "  请选择要回退的版本序号 [0-${#commits[@]}]: " pick
    if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#commits[@]}" ]; then
      target_hash=$(echo "${commits[$((pick-1))]}" | awk '{print $1}')
      read -p "  确认回退到提交 [ $target_hash ] 吗？(输入 y 确认): " confirm_rb
      if [ "$confirm_rb" = "y" ] || [ "$confirm_rb" = "Y" ]; then
        echo ""
        do_rb() { git reset --hard "$target_hash" && select_npm_silent && npm install --no-audit --no-fund; }
        run_silent "正在回退至版本 $target_hash 并重构依赖" do_rb
      fi
    fi
    read -p "  按回车返回..."; exec bash ~/start.sh ;;
  4)
    echo ""
    cd "$ST_DIR" || exit 1
    do_fix() { rm -rf node_modules package-lock.json && select_npm_silent && npm install --no-audit --no-fund; }
    run_silent "正在清理旧缓存并重新安装全部依赖" do_fix
    read -p "  按回车返回..."; exec bash ~/start.sh ;;
  5)
    echo ""
    BACKUP="$HOME/ST_Backup_$(date +%Y%m%d_%H%M%S).tar.gz"
    do_bak() { cd "$ST_DIR" && tar -czf "$BACKUP" data public/characters 2>/dev/null; }
    run_silent "正在压缩打包个人数据与角色卡" do_bak
    echo -e "  ${C_5}已保存至: $BACKUP${C_R}"; read -p "  按回车返回..."; exec bash ~/start.sh ;;
  6)
    echo -e "\n  ${C_6}【酒馆运行内存扩容设置】${C_R}"
    echo -e "  当前分配上限: ${C_3}${MEM_SIZE} MB${C_R}"
    echo -e "  [1] 4096 MB (推荐 8G 运存手机)"
    echo -e "  [2] 6144 MB (推荐 12G 运存手机)"
    echo -e "  [3] 8192 MB (推荐 16G+ 运存手机)"
    echo -e "  [4] 自定义输入 MB 数值"
    read -p "  请选择扩容档位 [1-4]: " m_pick
    case "$m_pick" in
      1) echo "4096" > "$MEM_CONF" ;;
      2) echo "6144" > "$MEM_CONF" ;;
      3) echo "8192" > "$MEM_CONF" ;;
      4) read -p "  请输入内存大小 (MB，纯数字如 5120): " c_mem
         [[ "$c_mem" =~ ^[0-9]+$ ]] && echo "$c_mem" > "$MEM_CONF" ;;
    esac
    echo -e "  ${C_5}[✓] 内存扩容配置已保存，下次启动酒馆自动生效！${C_R}"
    read -p "  按回车返回..."; exec bash ~/start.sh ;;
  8)
    echo -e "\n  ${C_8}【二次确认】此操作将彻底删除酒馆目录及所有数据！${C_R}"
    read -p "  确定卸载吗？(输入 y 确认 / 其他键取消): " confirm
    if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
      pkill -f "server.js" 2>/dev/null; rm -rf "$ST_DIR" ~/start.sh "$MEM_CONF"
      for r in "$PREFIX/etc/bash.bashrc" ~/.bashrc; do [ -f "$r" ] && sed -i "/start.sh/d" "$r" 2>/dev/null; done
      echo -e "  ${C_8}已彻底删除完毕。${C_R}"; exit 0
    else
      exec bash ~/start.sh
    fi ;;
  0) exit 0 ;;
  *) exec bash ~/start.sh ;;
esac
