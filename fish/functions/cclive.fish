function cclive --description 'Live Claude Code token/cost monitor for the current 5h block'
    npx --yes ccusage@20.1.2 blocks --live $argv
end
