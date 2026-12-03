set root (path resolve (status dirname)/..)
source $root/fish/functions/fish_prompt.fish

set raw (printf 'main\x1b]0;pwned\x07extra')
set clean (prompt_branch_text $raw)
if test "$clean" != "main]0;pwnedextra"
    echo "expected printable text with controls removed, got '$clean'" >&2
    exit 1
end

set raw (printf 'a\x01b\x7fc')
set clean (prompt_branch_text $raw)
if test "$clean" != abc
    echo "expected abc, got '$clean'" >&2
    exit 1
end

set clean (prompt_branch_text main)
if test "$clean" != main
    echo "plain branch was changed: '$clean'" >&2
    exit 1
end
