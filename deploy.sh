#!/usr/bin/env bash
# LibreTV backup-2025 一键更新部署（Cloudflare Pages Direct Upload）
# 用法：
#   ./deploy.sh                              # 使用本机 wrangler login 的凭据
#   CLOUDFLARE_API_TOKEN=xxx ./deploy.sh     # 或使用 API Token
#
# 注意：本仓库存在本地改动，上游若改动同一文件会导致 merge 中止：
#   - js/douban.js            豆瓣封面改走 /proxy（原直连被豆瓣 418 拦截）
#   - functions/proxy/[[path]].js  二进制响应按 arrayBuffer 读取（原 text() 会损坏图片/视频）
set -euo pipefail
cd "$(dirname "$0")"

: "${CLOUDFLARE_API_TOKEN:=}"   # 可选：不设置则使用本机 wrangler 的 OAuth 登录凭据
: "${CLOUDFLARE_ACCOUNT_ID:=}"  # 可选：同上
PROJECT="${PROJECT:-libretv}"
WRANGLER="./node_modules/.bin/wrangler"
STATIC_FILES="index.html watch.html player.html about.html js css libs image manifest.json robots.txt service-worker.js VERSION.txt"

if [ ! -x "$WRANGLER" ]; then
  npm install --no-save --no-package-lock wrangler@latest
fi

if [ -z "$CLOUDFLARE_API_TOKEN" ]; then
  echo "==> 未设置 CLOUDFLARE_API_TOKEN，使用本机 wrangler 登录凭据"
  if ! "$WRANGLER" whoami >/dev/null 2>&1; then
    echo "!! 未检测到有效登录，请先执行 ./node_modules/.bin/wrangler login --device" >&2
    exit 1
  fi
fi

# fork 工作流下 origin 指向自己的仓库，上游是 upstream；未配置则回退 origin
UPSTREAM_REMOTE="${UPSTREAM_REMOTE:-upstream}"
git remote get-url "$UPSTREAM_REMOTE" >/dev/null 2>&1 || UPSTREAM_REMOTE=origin

echo "==> 同步上游 backup-2025（$UPSTREAM_REMOTE）"
if git fetch "$UPSTREAM_REMOTE" backup-2025; then
  if git merge-base --is-ancestor FETCH_HEAD HEAD; then
    echo "    已包含上游最新提交"
  elif git merge-base --is-ancestor HEAD FETCH_HEAD; then
    git merge --ff-only FETCH_HEAD
  else
    echo "!! 当前分支与上游分叉，跳过自动合并以免覆盖本地改动" >&2
    echo "   需要时手动执行：git rebase FETCH_HEAD" >&2
  fi
else
  echo "!! 拉取上游失败（网络/代理问题），跳过同步，直接部署当前本地文件" >&2
fi

echo "==> 整理静态目录"
rm -rf dist
mkdir -p dist
cp -r $STATIC_FILES dist/

echo "==> 部署到 Pages 项目 $PROJECT"
# functions/ 必须位于当前工作目录，wrangler 会自动打包上传
"$WRANGLER" pages deploy dist \
  --project-name="$PROJECT" \
  --branch=main \
  --commit-dirty=true
