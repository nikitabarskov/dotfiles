bash_files := "install.sh bootstrap.sh .aliases scripts/install-zen.sh scripts/remove-headroom.sh scripts/remove-tokensave.sh"
python_files := "scripts/clean-agent-config.py"
sh_files := ".profile .xprofile"

default:
    just --list

configure:
    mise install

fix:
    mise fmt --verbose --all
    oxfmt --write .
    shfmt --write .
    just --fmt

validate:
    mise fmt --check
    oxfmt --check .
    shellcheck --shell=bash {{ bash_files }}
    shellcheck --shell=sh -x --exclude=SC1091 {{ sh_files }}
    zsh -fn .environment
    python3 -I -c 'import ast, sys; [ast.parse(open(path).read(), path) for path in sys.argv[1:]]' {{ python_files }}
    shfmt --diff .

mise_args := ""

upgrade target="":
    mise upgrade {{ mise_args }} --local --bump {{ target }}

lock:
    mise lock {{ mise_args }} --platform linux-x64 --platform macos-arm64

use target:
    mise use {{ mise_args }} {{ target }}
