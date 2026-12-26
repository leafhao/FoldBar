#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=${GITHUB_REPOSITORY:?Run from the release workflow}
sha=$(git rev-parse HEAD)
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
tag="v$version"
# Keep the version tag anchored to its first commit, including on reruns.
if git show-ref --verify --quiet "refs/tags/$tag" && [[ $(git rev-list -1 "$tag") != "$sha" ]]; then
    tag="$tag-build.${sha:0:12}"
fi
if git show-ref --verify --quiet "refs/tags/$tag"; then
    test "$(git rev-list -1 "$tag")" = "$sha"
fi

cd .build/release
shasum -a 256 -c FoldBar.dmg.sha256
if ! gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
    latest=false
    if [[ $(gh api "repos/$repo/commits/main" --jq .sha) == "$sha" ]]; then
        latest=true
    fi
    cat > notes.md <<EOF
**[下载 FoldBar.dmg](https://github.com/$repo/releases/download/$tag/FoldBar.dmg)** · [SHA-256 校验文件](https://github.com/$repo/releases/download/$tag/FoldBar.dmg.sha256)

适用于运行 macOS 27 的 Apple 芯片 Mac，已在 macOS 27.3 上验证折叠功能。安装包包含 arm64 和 x86_64 两种架构。折叠依赖 macOS 27 私有接口，Intel Mac 和 macOS 26 不受支持。

1. 更新前先退出正在运行的 FoldBar。
2. 双击 DMG，把 FoldBar 拖到右侧的「应用程序」文件夹，从「应用程序」启动。
3. 打开图标栏设置，勾选想收起的应用。基本折叠无需额外授权。

应用使用临时签名，未经 Apple 公证。首次打开可能被系统拦截。请核实来源并参阅 [Apple 的安全打开说明](https://support.apple.com/zh-cn/102445)。更新后可能需要重新确认应用控制权限。

[使用说明与已知限制](https://github.com/$repo/blob/$sha/README.md) · [查看本次提交](https://github.com/$repo/commit/$sha)
EOF
    gh release create "$tag" --repo "$repo" --target "$sha" --latest="$latest" \
        --title "FoldBar $tag" --notes-file notes.md FoldBar.dmg FoldBar.dmg.sha256
fi

# Reruns check the existing release without replacing published files.
test "$(gh api "repos/$repo/commits/$tag" --jq .sha)" = "$sha"
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
gh release download "$tag" --repo "$repo" -p FoldBar.dmg -p FoldBar.dmg.sha256 -D "$check"
(cd "$check" && shasum -a 256 -c FoldBar.dmg.sha256)
../../Scripts/verify-dmg.sh "$check/FoldBar.dmg"
