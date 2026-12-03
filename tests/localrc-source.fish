if test "$HOME" = /Users/davidg
    echo "refusing to run against the real home" >&2
    exit 1
end

set root (path resolve (status dirname)/..)

function write_localrc -a mode
    printf '%s\n' 'set -g LOCALRC_RAN 1' >$HOME/.localrc.fish
    chmod $mode $HOME/.localrc.fish
    if set -q LOCALRC_RAN
        set -e LOCALRC_RAN
    end
end

function reload_config
    source $root/fish/config.fish
end

write_localrc 644
reload_config
if not set -q LOCALRC_RAN
    echo "mode 644 was not sourced" >&2
    exit 1
end

write_localrc 600
reload_config
if not set -q LOCALRC_RAN
    echo "mode 600 was not sourced" >&2
    exit 1
end

write_localrc 664
reload_config
if set -q LOCALRC_RAN
    echo "mode 664 was sourced" >&2
    exit 1
end

write_localrc 646
reload_config
if set -q LOCALRC_RAN
    echo "mode 646 was sourced" >&2
    exit 1
end

write_localrc 666
reload_config
if set -q LOCALRC_RAN
    echo "mode 666 was sourced" >&2
    exit 1
end

rm -f $HOME/.localrc.fish
if set -q LOCALRC_RAN
    set -e LOCALRC_RAN
end
reload_config
if set -q LOCALRC_RAN
    echo "missing localrc set LOCALRC_RAN" >&2
    exit 1
end
