# ghcd: cd to a ghq-managed repository selected via fzf
ghcd() {
  local repo
  repo=$(ghq list | fzf --preview "bat --color=always --style=plain $(ghq root)/{}/README.md 2>/dev/null || ls $(ghq root)/{}") && cd "$(ghq root)/$repo"
}

# git worktree add and cd
gwa() {
  local branch=""
  for arg in "$@"; do
    case "$arg" in
      --branch=*) branch="${arg#--branch=}" ;;
      *) branch="$arg" ;;
    esac
  done
  if [ -z "$branch" ]; then
    branch=$(git branch -a --format='%(refname:short)' | fzf)
    [ -z "$branch" ] && return 1
    # リモートブランチのプレフィックスを除去
    branch="${branch#origin/}"
  fi
  local repo=$(basename $(git rev-parse --show-toplevel))
  local dir=~/projects/.worktrees/$repo/$(echo "$branch" | tr '/' '-')
  # 既にworktreeが存在する場合はcdのみ
  if [ -d "$dir" ]; then
    echo "Worktree already exists, changing directory."
    cd "$dir"
  elif git show-ref --verify --quiet "refs/heads/$branch"; then
    git worktree add "$dir" "$branch" && cd "$dir"
  else
    git worktree add -b "$branch" "$dir" && cd "$dir"
  fi
}

# git worktree cd (fzf)
gwc() {
  local dir
  dir=$(git worktree list | tail -n +2 | fzf | awk '{print $1}') && [ -n "$dir" ] && cd "$dir"
}

# git worktree remove
gwr() {
  local branch="$1"
  if [ -z "$branch" ]; then
    echo "Usage: gwr <branch-name>"
    return 1
  fi
  local repo=$(basename $(git rev-parse --show-toplevel))
  local dir=~/projects/.worktrees/$repo/$(echo "$branch" | tr '/' '-')
  git worktree remove "$dir"
}

# git workspace add: 名前付きworktreeを追加 (gws-add foo)
gws-add() {
  local name="$1"
  if [ -z "$name" ]; then
    echo "Usage: gws-add <name>"
    return 1
  fi
  local toplevel=$(git rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$toplevel" ]; then
    echo "Not a git repository."
    return 1
  fi
  local repo=$(basename "$toplevel")
  local dir=~/projects/.worktrees/$repo/$name
  if [ -d "$dir" ]; then
    echo "$name already exists."
    return 1
  fi
  git worktree add "$dir" && echo "Created $name" && cd "$dir"
}

# git workspace cd: worktreeに移動 (gws foo → 指定, gws → fzfで選択)
gws() {
  local toplevel=$(git rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$toplevel" ]; then
    echo "Not a git repository."
    return 1
  fi
  local repo=$(basename "$toplevel")
  local base=~/projects/.worktrees/$repo
  if [ -n "$1" ]; then
    local dir="$base/$1"
    if [ -d "$dir" ]; then
      cd "$dir"
    else
      echo "$1 does not exist. Run gws-add $1 first."
      return 1
    fi
  else
    local dir
    dir=$(git worktree list | tail -n +2 | while read line; do
      local path=$(echo "$line" | awk '{print $1}')
      local name=$(basename "$path")
      local branch=$(echo "$line" | sed 's/.*\[\(.*\)\]/\1/')
      echo "$name ($branch)"
    done | fzf | awk '{print $1}')
    [ -n "$dir" ] && cd "$base/$dir"
  fi
}
