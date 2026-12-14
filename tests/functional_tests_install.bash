#===================================================
#
#    Copyright (c) 2026
#      Hybrid-handler Team
#
#    GNU General Public License (GPLv3 or later)
#
#===================================================

# NOTE: These tests run the real initialize.bash with all external commands replaced by a mock
#       (see mocks/install_commands_mock.bash) placed first in the PATH. Nothing is downloaded or
#       compiled; what is checked is the logic of the script: where it works, which versions it
#       checks out, which options it gives to cmake and make, and that it can be safely re-run.

function __static__Prepare_Install_Sandbox()
{
    # Layout: ./work (copy of the script, the future installation dir), ./elsewhere (cwd used to
    # run the script), ./mock_bin (mocked commands) and ./brew_prefix (fake Homebrew)
    local command_name
    mkdir -p 'work' 'elsewhere' 'mock_bin' "brew_prefix/bin" "brew_prefix/opt/gsl"
    cp "${HYBRIDT_repository_top_level_path}/initialize.bash" 'work/'
    for command_name in git curl tar make cmake brew uname; do
        ln -s "${HYBRIDT_repository_top_level_path}/tests/mocks/install_commands_mock.bash" \
            "mock_bin/${command_name}"
    done
    if [[ "${1-}" != 'no-gcc' ]]; then
        touch 'brew_prefix/bin/g++-15'
        chmod +x 'brew_prefix/bin/g++-15'
    fi
    sandbox=$(pwd -P)
    export INSTALL_MOCK_BREW_PREFIX="${sandbox}/brew_prefix"
}

function __static__Run_Install_Script()
{
    export INSTALL_MOCK_LOG="${sandbox}/$1"
    : > "${INSTALL_MOCK_LOG}"
    (cd 'elsewhere' && PATH="${sandbox}/mock_bin:${PATH}" bash "${sandbox}/work/initialize.bash")
}

function __static__Expect_Log_Line()
{
    if ! grep -qF -- "$1" "$2"; then
        Print_Error 'Expected line not found in mocked commands log: ' --emph "$1"
        return 1
    fi
}

function Functional_Test__install-script()
{
    local sandbox log failures=0
    __static__Prepare_Install_Sandbox
    log='first_run.log'
    if ! __static__Run_Install_Script "${log}"; then
        Print_Error 'The installation script unexpectedly failed.'
        return 1
    fi
    # Script works in its own folder, independently of the cwd it is called from
    if [[ "$(cat work/framework.env)" != "FRAMEWORK_ROOT=${sandbox}/work" ]]; then
        Print_Error 'Wrong content of ' --emph 'framework.env' '.'
        ((failures++))
    fi
    local -r expected_content='./brew_prefix ./elsewhere ./first_run.log ./mock_bin ./work '
    if [[ $(find . -mindepth 1 -maxdepth 1 | sort | tr '\n' ' ') != "${expected_content}" ]]; then
        Print_Error 'The installation script created files outside of its own folder.'
        ((failures++))
    fi
    # Versions and build options
    __static__Expect_Log_Line "git -C smash checkout SMASH-3.4.2" "${log}" || ((failures++))
    __static__Expect_Log_Line "git -C smash-hadron-sampler checkout SMASH-hadron-sampler-3.4" "${log}" || ((failures++))
    __static__Expect_Log_Line "make -C vhlle -j4 CXX=${sandbox}/brew_prefix/bin/g++-15" "${log}" || ((failures++))
    __static__Expect_Log_Line "${sandbox}/work/smash/build | cmake .." "${log}" || ((failures++))
    __static__Expect_Log_Line "-DCMAKE_INSTALL_PREFIX=${sandbox}/work/smash-install" "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "-DPythia_CONFIG_EXECUTABLE=${sandbox}/work/pythia8316/bin/pythia8-config" "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "${sandbox}/work/smash-hadron-sampler/build | cmake .. -DCMAKE_PREFIX_PATH=${sandbox}/work/smash-install/" \
        "${log}" || ((failures++))
    # EoS links point to the vhlle_params folder inside the installation
    if [[ "$(readlink work/eos)" != 'vhlle_params/eos' || "$(readlink work/tables)" != 'vhlle_params/tables' ]]; then
        Print_Error 'Wrong ' --emph 'eos' ' and/or ' --emph 'tables' ' symlinks.'
        ((failures++))
    fi
    # Second run: nothing is downloaded or cloned again and the script still succeeds
    if ! __static__Run_Install_Script 'second_run.log'; then
        Print_Error 'Second run of the installation script unexpectedly failed.'
        return 1
    fi
    if grep -qE ' \| (curl|tar) | git clone' 'second_run.log'; then
        Print_Error 'Second run of the installation script downloaded something again.'
        ((failures++))
    fi
    [[ ${failures} -eq 0 ]]
}
