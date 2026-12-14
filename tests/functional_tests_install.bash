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
    for command_name in git curl tar make cmake brew uname unzip; do
        ln -s "${HYBRIDT_repository_top_level_path}/tests/mocks/install_commands_mock.bash" \
            "mock_bin/${command_name}"
    done
    if [[ "${1-}" != 'no-gcc' ]]; then
        touch 'brew_prefix/bin/g++-15'
        chmod +x 'brew_prefix/bin/g++-15'
    fi
    sandbox=$(pwd -P)
    # The user's environment must not influence the tests (the script honors these variables)
    unset CODEBASES_DIR PATH_TO_VHLLE PATH_TO_VHLLE_PARAMS PATH_TO_PYTHIA PATH_TO_EIGEN \
        PATH_TO_SMASH PATH_TO_SMASH_INSTALL PATH_TO_SAMPLER NPROCESS SKIP_TEST_RUN
    export INSTALL_MOCK_BREW_PREFIX="${sandbox}/brew_prefix"
}

function __static__Run_Install_Script()
{
    export INSTALL_MOCK_LOG="${sandbox}/$1"
    : > "${INSTALL_MOCK_LOG}"
    (cd 'elsewhere' && SKIP_TEST_RUN='TRUE' PATH="${sandbox}/mock_bin:${PATH}" bash "${sandbox}/work/initialize.bash")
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
    local sandbox log failures=0 prefix
    __static__Prepare_Install_Sandbox
    prefix="${sandbox}/work/codebases/smash-install"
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
    __static__Expect_Log_Line \
        "git -C ${sandbox}/work/codebases/smash checkout SMASH-3.4.2" "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "git -C ${sandbox}/work/codebases/smash-hadron-sampler checkout SMASH-hadron-sampler-3.4" \
        "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "make -C ${sandbox}/work/codebases/vhlle -j4 CXX=${sandbox}/brew_prefix/bin/g++-15" "${log}" || ((failures++))
    __static__Expect_Log_Line "${sandbox}/work/codebases/smash/build | cmake .." "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "-DCMAKE_INSTALL_PREFIX=${sandbox}/work/codebases/smash-install" "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "-DPythia_CONFIG_EXECUTABLE=${sandbox}/work/codebases/pythia8316/bin/pythia8-config" "${log}" || ((failures++))
    __static__Expect_Log_Line \
        "${sandbox}/work/codebases/smash-hadron-sampler/build | cmake .. -DCMAKE_PREFIX_PATH=${prefix}/" \
        "${log}" || ((failures++))
    # EoS links in the vHLLE folder point to the vhlle_params folder
    if [[ "$(readlink work/codebases/vhlle/eos)" != "${sandbox}/work/codebases/vhlle_params/eos" ]]; then
        Print_Error 'Wrong ' --emph 'eos' ' symlink.'
        ((failures++))
    fi
    # The zipped CMF equation of state is unpacked
    __static__Expect_Log_Line "${sandbox}/work/codebases/vhlle_params/eos | unzip -q cmfe.zip" "${log}" \
        || ((failures++))
    if [[ ! -f work/codebases/vhlle_params/eos/cmfe.dat ]]; then
        Print_Error 'The equation of state ' --emph 'cmfe.zip' ' was not unzipped.'
        ((failures++))
    fi
    # Second run: nothing is downloaded or cloned again and the script still succeeds
    if ! __static__Run_Install_Script 'second_run.log'; then
        Print_Error 'Second run of the installation script unexpectedly failed.'
        return 1
    fi
    if grep -qE ' \| (curl|tar|make|cmake|git|unzip) ' 'second_run.log'; then
        Print_Error 'Second run of the installation script downloaded or built something again.'
        ((failures++))
    fi
    [[ ${failures} -eq 0 ]]
}

function Functional_Test__install-script-existing-codebases()
{
    # vHLLE and SMASH are already installed in custom folders: they must be used and left untouched
    local sandbox log
    __static__Prepare_Install_Sandbox
    mkdir -p 'my_vhlle/eos' 'my_smash/build' 'my_smash/cmake' 'work/codebases/smash-install'
    touch 'my_vhlle/eos/cmfe.zip' 'my_vhlle/eos/cmfe.dat' 'my_vhlle/hlle_visc' 'my_smash/build/smash'
    chmod +x 'my_vhlle/hlle_visc' 'my_smash/build/smash'
    export PATH_TO_VHLLE="${sandbox}/my_vhlle" PATH_TO_SMASH="${sandbox}/my_smash"
    log='run.log'
    if ! __static__Run_Install_Script "${log}"; then
        Print_Error 'The installation script unexpectedly failed with already installed codebases.'
        unset PATH_TO_VHLLE PATH_TO_SMASH
        return 1
    fi
    unset PATH_TO_VHLLE PATH_TO_SMASH
    if grep -qE "my_vhlle|vhlle.git|vhlle_params|my_smash/build \| (cmake|make)|smash.git" "${log}"; then
        Print_Error 'The installation script touched already installed codebases.'
        return 1
    fi
    # Only the sampler still has to be built, against the existing SMASH install
    __static__Expect_Log_Line "${sandbox}/work/codebases/smash-hadron-sampler/build | cmake .." "${log}"
}
