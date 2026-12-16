#!/usr/bin/env bash
# ساخت/بهروزرسانی ریپوی «agent» و پوش آینهٔ محلی.
# توکن فقط از متغیر محیطی GITHUB_TOKEN خوانده میشود — نه argv، نه URL، نه لاگ.
set -euo pipefail

if (($#)); then
  echo "❌ توکن را به عنوان آرگومان ندهید: GITHUB_TOKEN=ghp_... $0" >&2
  exit 1
fi
TOKEN="${GITHUB_TOKEN:-}"
if [[ -z "$TOKEN" ]]; then
  echo "❌ توکن ندادید: GITHUB_TOKEN=ghp_... $0" >&2
  exit 1
fi

MIRROR_DIR="${MIRROR_DIR:-$HOME/agent-repo}"
REPO_NAME="${REPO_NAME:-agent}"
REPO_DESC="دستیار هوشمند سیآنِت — پنل مدیریت، ایجنت تلگرام، اسکرپر، ووکامرس، فاکتور خودکار و گزارش روزانه"

#ERR trap must never print ${BASH_COMMAND}: it would leak the token-bearing URL.
trap 'echo "❌ خطا در اسکریپت (خط ${LINENO})" >&2' ERR

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
printf 'Authorization: Bearer %s\n' "$TOKEN" > "$TMP_DIR/auth-header"
cat > "$TMP_DIR/askpass" <<'ASK'
#!/usr/bin/env bash
printf '%s\n' "${GITHUB_TOKEN:-}"
ASK
chmod 700 "$TMP_DIR/askpass"
export GIT_ASKPASS="$TMP_DIR/askpass"
export GIT_TERMINAL_PROMPT=0

curl_auth() { curl -sS --fail -H "@$TMP_DIR/auth-header" -H 'Accept: application/vnd.github+json' "$@"; }

echo "۱) تشخیص اکانت گیت	hاب..."
GH_USER=$(curl_auth https://api.github.com/user |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["login"])')
echo "   ✅ اکانت: $GH_USER"

echo "۲) اطمینان از وجود ریپو (خصوصی)..."
CODE=$(curl -sS -o "$TMP_DIR/create.json" -w '%{http_code}' -X POST \
  -H "@$TMP_DIR/auth-header" -H 'Accept: application/vnd.github+json' \
  https://api.github.com/user/repos \
  -d "{\"name\":\"$REPO_NAME\",\"private\":true,\"description\":\"$REPO_DESC\",\"has_issues\":true,\"has_wiki\":false}")
case "$CODE" in
  201) echo "   ✅ ریپو ساخته شد: https://github.com/$GH_USER/$REPO_NAME" ;;
  422) echo "   ℹ️  ریپو از قبل وجود دارد — ادامه با پوش." ;;
  *) echo "   ❌ ساخت ریپو ناموفق (HTTP $CODE)" >&2; cat "$TMP_DIR/create.json" >&2; exit 1 ;;
esac

echo "۳) بررسی آینهٔ محلی..."
[[ -d "$MIRROR_DIR/.git" ]] || { echo "❌ $MIRROR_DIR یک ریپوی git نیست" >&2; exit 1; }
cd "$MIRROR_DIR"
git remote set-url origin "https://github.com/$GH_USER/$REPO_NAME.git"

echo "۴) پوش main..."
git push origin main:main
echo "   ✅ پوش انجام شد."

echo "۵) راستیآزمایی..."
LS_OUT=$(git ls-remote origin refs/heads/main)
LOCAL_HEAD=$(git rev-parse main)
REMOTE_HEAD=$(printf '%s' "$LS_OUT" | awk '{print $1}')
[[ "$LOCAL_HEAD" == "$REMOTE_HEAD" ]] || {
  echo "   ❌ ناهمخوانی: محلی=$LOCAL_HEAD ریموت=$REMOTE_HEAD" >&2; exit 1
}
echo "   ✅ سرور گیت	hاب روی $LOCAL_HEAD است"
echo
echo "🎉 تمام شد: https://github.com/$GH_USER/$REPO_NAME"
echo "   توکن فقط در متغیر محیطی همین فرایند بود و ذخیره نشد."
