#!/usr/bin/env bash
#===================================================
#
#    Copyright (c) 2026
#      Hybrid-handler Team
#
#    GNU General Public License (GPLv3 or later)
#
#===================================================

# Single mock used for all external commands called by initialize.bash (git, curl, tar, make,
# cmake, brew, uname). It is meant to be symlinked under each command name in a folder placed
# at the beginning of the PATH. Each call is logged to ${INSTALL_MOCK_LOG} as "<cwd> | <command> <args>"
# and just enough side effects are produced for the installer to proceed.

command_name=$(basename "$0")
printf '%s | %s %s\n' "$(pwd -P)" "${command_name}" "$*" >> "${INSTALL_MOCK_LOG}"

case "${command_name}" in
    uname)
        printf 'Darwin\n'
        ;;
    brew)
        [[ "$1" = '--prefix' ]] && printf '%s\n' "${INSTALL_MOCK_BREW_PREFIX}"
        ;;
    git)
        args=("$@")
        if [[ "${args[0]}" = 'clone' ]]; then
            mkdir -p "${args[2]}/.git"
            case "$(basename "${args[2]}")" in
                smash) mkdir -p "${args[2]}/cmake" ;;
                vhlle_params) mkdir -p "${args[2]}/eos" && touch "${args[2]}/eos/cmfe.zip" ;;
            esac
        fi
        ;;
    curl)
        while [[ $# -gt 0 ]]; do
            [[ "$1" = '-o' ]] && touch "$2"
            shift
        done
        ;;
    tar)
        case "$2" in
            pythia*)
                mkdir -p pythia8316/bin
                printf '#!/usr/bin/env bash\necho "configure $*" >> "${INSTALL_MOCK_LOG}"\n' > pythia8316/configure
                chmod +x pythia8316/configure
                touch pythia8316/bin/pythia8-config
                ;;
            eigen*)
                mkdir -p eigen-3.3.9
                ;;
        esac
        ;;
    make)
        case "$(basename "$(pwd -P)")" in
            pythia8316) mkdir -p lib && touch lib/libpythia8.a ;;
            build)
                case "$(basename "$(dirname "$(pwd -P)")")" in
                    smash-hadron-sampler) touch sampler && chmod +x sampler ;;
                    smash) touch smash && chmod +x smash ;;
                esac
                ;;
        esac
        if [[ "$1" = '-C' ]]; then
            touch "$2/hlle_visc" && chmod +x "$2/hlle_visc"
        fi
        ;;
    unzip)
        touch cmfe.dat
        ;;
    cmake) ;;
esac
exit 0
