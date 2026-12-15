#!/usr/bin/env bash
#===================================================
#
#    Copyright (c) 2026
#      Hybrid-handler Team
#
#    GNU General Public License (GPLv3 or later)
#
#===================================================

# Install everything needed by the Hybrid-handler
#
# Each codebase has a default location below (absolute paths!), by default in the 'codebases' subfolder.
# Any of them can be changed either by editing this file or from the environment, e.g.
#
#    PATH_TO_VHLLE=/opt/vhlle PATH_TO_SMASH=$HOME/smash ./initialize.bash
#
# For each codebase the script checks whether it is already there and it only does what is still missing:
#  - folder missing                      -> clone/download it into the default folder and build it;
#  - folder there, but not built         -> build it (the existing folder is used as it is);
#  - folder there and already built      -> nothing is done.
# The script can therefore be safely re-run. Set SKIP_TEST_RUN=TRUE to skip the final test simulation.

set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SMASH_VERSION="3.4.2"
SAMPLER_VERSION="3.4"
PYTHIA_VERSION="8316"
EIGEN_VERSION="3.3.9"

# ------------------------------------------------------------------------------------ default locations
# By default everything is installed in the 'codebases' subfolder, which is ignored by git and by the
# formatting checks of the handler. Change CODEBASES_DIR to move all codebases or the single PATH_TO_*.
CODEBASES_DIR="${CODEBASES_DIR:-${BASEDIR}/codebases}"
PATH_TO_VHLLE="${PATH_TO_VHLLE:-${CODEBASES_DIR}/vhlle}"
PATH_TO_VHLLE_PARAMS="${PATH_TO_VHLLE_PARAMS:-${CODEBASES_DIR}/vhlle_params}"
PATH_TO_PYTHIA="${PATH_TO_PYTHIA:-${CODEBASES_DIR}/pythia${PYTHIA_VERSION}}"
PATH_TO_EIGEN="${PATH_TO_EIGEN:-${CODEBASES_DIR}/eigen-${EIGEN_VERSION}}"
PATH_TO_SMASH="${PATH_TO_SMASH:-${CODEBASES_DIR}/smash}"
PATH_TO_SMASH_INSTALL="${PATH_TO_SMASH_INSTALL:-${CODEBASES_DIR}/smash-install}"
PATH_TO_SAMPLER="${PATH_TO_SAMPLER:-${CODEBASES_DIR}/smash-hadron-sampler}"

NPROCESS="${NPROCESS:-4}"
SKIP_TEST_RUN="${SKIP_TEST_RUN:-FALSE}"

# What identifies a codebase as already built
VHLLE_EXECUTABLE="${PATH_TO_VHLLE}/hlle_visc"
SMASH_EXECUTABLE="${PATH_TO_SMASH}/build/smash"
SAMPLER_EXECUTABLE="${PATH_TO_SAMPLER}/build/sampler"
PYTHIA_CONFIG="${PATH_TO_PYTHIA}/bin/pythia8-config"

cd "${BASEDIR}"
mkdir -p "${CODEBASES_DIR}"
echo "installation directory is ${BASEDIR}"
echo "codebases are installed in ${CODEBASES_DIR}"
echo "FRAMEWORK_ROOT=${BASEDIR}" > "${BASEDIR}/framework.env"
echo "Wrote framework.env with FRAMEWORK_ROOT=${BASEDIR}"

# ------------------------------------------------------------------------------------ helper functions
# Clone a repository into a folder unless that is there already, then check out the requested ref.
# An already existing folder is never touched (it might be the user's own clone).
clone_if_missing()
{
    local url=$1 dir=$2 ref=${3:-}
    if [[ -d "${dir}" && -n "$(ls -A "${dir}")" ]]; then
        echo "Found existing ${dir}, not cloning."
        return
    fi
    git clone "${url}" "${dir}"
    if [[ -n "${ref}" ]]; then
        git -C "${dir}" checkout "${ref}"
    fi
}

pythia_is_built()
{
    local lib
    for lib in "${PATH_TO_PYTHIA}"/lib/libpythia8.{a,dylib,so}; do
        [[ -f "${lib}" ]] && return 0
    done
    return 1
}

# vHLLE needs OpenMP. On macOS Apple clang (what 'g++' is there) does not support -fopenmp,
# hence use Homebrew's GCC. Everything else (Pythia, SMASH, sampler) builds with Apple clang.
VHLLE_MAKE_ARGS=()
set_up_vhlle_compiler()
{
    [[ "$(uname)" == "Darwin" ]] || return 0
    if ! command -v brew > /dev/null; then
        echo "Homebrew is required on macOS (needed: gcc gsl cmake wget root)." >&2
        exit 1
    fi
    local brew_prefix gxx='' candidate opt
    brew_prefix="$(brew --prefix)"
    for candidate in "${brew_prefix}"/bin/g++-[0-9]*; do
        [[ -x "${candidate}" ]] && gxx="${candidate}" # glob is sorted, so last = newest
    done
    if [[ -z "${gxx}" ]]; then
        echo "Homebrew GCC not found. Install it with: brew install gcc" >&2
        exit 1
    fi
    if [[ ! -d "${brew_prefix}/opt/gsl" ]]; then
        echo "GSL not found. Install it with: brew install gsl" >&2
        exit 1
    fi
    opt="-O3 -flto=auto -fno-math-errno -fopenmp"
    VHLLE_MAKE_ARGS=(
        "CXX=${gxx}" "LD=${gxx}"
        "CXXFLAGS=-Wall ${opt} -mcpu=native -I${brew_prefix}/include"
        "LDFLAGS=${opt} -mcpu=native -L${brew_prefix}/lib"
    )
}

# ------------------------------------------------------------------------------------ what is to be done?
need_sampler='FALSE'
need_smash='FALSE'
[[ -x "${SAMPLER_EXECUTABLE}" ]] || need_sampler='TRUE'
[[ -x "${SMASH_EXECUTABLE}" ]] || need_smash='TRUE'
# The sampler is built against an installed SMASH
if [[ "${need_sampler}" = 'TRUE' && ! -d "${PATH_TO_SMASH_INSTALL}" ]]; then
    need_smash='TRUE'
fi

# ------------------------------------------------------------------------------------ vHLLE
if [[ -x "${VHLLE_EXECUTABLE}" ]]; then
    echo "vHLLE already built (${VHLLE_EXECUTABLE}), skipping."
else
    clone_if_missing https://github.com/yukarpenko/vhlle.git "${PATH_TO_VHLLE}"
    set_up_vhlle_compiler
    make -C "${PATH_TO_VHLLE}" -j"${NPROCESS}" "${VHLLE_MAKE_ARGS[@]}"
fi

# ------------------------------------------------------------------------------------ EoS tables
# The handler looks for the 'eos' folder next to the vHLLE executable.
for folder in eos; do
    if [[ -e "${PATH_TO_VHLLE}/${folder}" ]]; then
        echo "Found ${PATH_TO_VHLLE}/${folder}, skipping."
        continue
    fi
    clone_if_missing https://github.com/yukarpenko/vhlle_params.git "${PATH_TO_VHLLE_PARAMS}"
    if [[ ! -e "${PATH_TO_VHLLE_PARAMS}/${folder}" ]] && [[ -d "${PATH_TO_VHLLE_PARAMS}/.git" ]]; then
        # Existing clone with the folder deleted: restore it from git
        git -C "${PATH_TO_VHLLE_PARAMS}" checkout -- "${folder}"
    fi
    ln -sfn "${PATH_TO_VHLLE_PARAMS}/${folder}" "${PATH_TO_VHLLE}/${folder}"
done

# vHLLE reads the CMF equation of state from eos/cmfe.dat, but this is only shipped zipped
EOS_FOLDER="${PATH_TO_VHLLE}/eos"
if [[ -f "${EOS_FOLDER}/cmfe.zip" ]]; then
    if [[ -f "${EOS_FOLDER}/cmfe.dat" ]]; then
        echo "Found ${EOS_FOLDER}/cmfe.dat, skipping unzip."
    else
        if ! command -v unzip > /dev/null; then
            echo "Command 'unzip' not found, unable to unpack ${EOS_FOLDER}/cmfe.zip." >&2
            exit 1
        fi
        echo "Unzipping ${EOS_FOLDER}/cmfe.zip"
        (cd "${EOS_FOLDER}" && unzip -q cmfe.zip)
    fi
fi

# ------------------------------------------------------------------------------------ Pythia
if [[ "${need_smash}" = 'TRUE' || "${need_sampler}" = 'TRUE' ]]; then
    if pythia_is_built; then
        echo "Pythia already built (${PATH_TO_PYTHIA}), skipping."
    else
        if [[ ! -d "${PATH_TO_PYTHIA}" ]]; then
            (
                cd "${CODEBASES_DIR}"
                curl -fL -o "pythia${PYTHIA_VERSION}.tgz" \
                    "https://pythia.org/releases/pythia83/pythia${PYTHIA_VERSION}.tgz"
                tar xf "pythia${PYTHIA_VERSION}.tgz"
                rm "pythia${PYTHIA_VERSION}.tgz"
            )
            # The archive unpacks in CODEBASES_DIR, move it where requested if needed
            if [[ "${PATH_TO_PYTHIA}" != "${CODEBASES_DIR}/pythia${PYTHIA_VERSION}" ]]; then
                mv "${CODEBASES_DIR}/pythia${PYTHIA_VERSION}" "${PATH_TO_PYTHIA}"
            fi
        fi
        (cd "${PATH_TO_PYTHIA}" && ./configure --cxx-common='-std=c++17 -O3 -fPIC -pthread' \
            && make -j"${NPROCESS}")
    fi
fi

# ------------------------------------------------------------------------------------ Eigen (header only)
if [[ "${need_smash}" = 'TRUE' ]]; then
    if [[ -d "${PATH_TO_EIGEN}" ]]; then
        echo "Found existing ${PATH_TO_EIGEN}, skipping."
    else
        (
            cd "${CODEBASES_DIR}"
            curl -fL -o "eigen-${EIGEN_VERSION}.tar.gz" \
                "https://gitlab.com/libeigen/eigen/-/archive/${EIGEN_VERSION}/eigen-${EIGEN_VERSION}.tar.gz"
            tar xf "eigen-${EIGEN_VERSION}.tar.gz"
            rm "eigen-${EIGEN_VERSION}.tar.gz"
        )
        if [[ "${PATH_TO_EIGEN}" != "${CODEBASES_DIR}/eigen-${EIGEN_VERSION}" ]]; then
            mv "${CODEBASES_DIR}/eigen-${EIGEN_VERSION}" "${PATH_TO_EIGEN}"
        fi
    fi
fi

# ------------------------------------------------------------------------------------ SMASH
if [[ "${need_smash}" = 'TRUE' ]]; then
    clone_if_missing https://github.com/smash-transport/smash.git "${PATH_TO_SMASH}" "SMASH-${SMASH_VERSION}"
    mkdir -p "${PATH_TO_SMASH}/build"
    (
        cd "${PATH_TO_SMASH}/build"
        cmake .. \
            -DCMAKE_PREFIX_PATH="${PATH_TO_EIGEN}/" \
            -DPythia_CONFIG_EXECUTABLE="${PYTHIA_CONFIG}" \
            -DCMAKE_INSTALL_PREFIX="${PATH_TO_SMASH_INSTALL}"
        make -j"${NPROCESS}"
        make install
    )
else
    echo "SMASH already built (${SMASH_EXECUTABLE}), skipping."
fi

# ------------------------------------------------------------------------------------ SMASH-hadron-sampler
if [[ "${need_sampler}" = 'TRUE' ]]; then
    clone_if_missing https://github.com/smash-transport/smash-hadron-sampler.git "${PATH_TO_SAMPLER}" \
        "SMASH-hadron-sampler-${SAMPLER_VERSION}"
    cp -R "${PATH_TO_SMASH}/cmake" "${PATH_TO_SAMPLER}/"
    mkdir -p "${PATH_TO_SAMPLER}/build"
    (
        cd "${PATH_TO_SAMPLER}/build"
        cmake .. \
            -DCMAKE_PREFIX_PATH="${PATH_TO_SMASH_INSTALL}/" \
            -DPythia_CONFIG_EXECUTABLE="${PYTHIA_CONFIG}"
        make -j"${NPROCESS}"
    )
else
    echo "SMASH-hadron-sampler already built (${SAMPLER_EXECUTABLE}), skipping."
fi

echo "--- Installation of the codebases is finished ---"

# ------------------------------------------------------------------------------------ test run
if [[ "${SKIP_TEST_RUN}" = 'TRUE' ]]; then
    echo "Skipping the test run as requested."
    exit 0
fi
echo "--- Running a test simulation ---"
# The test configuration is created from the predefined one, unless there is already a hybrid.yaml
if [[ -f hybrid.yaml ]]; then
    echo "Using existing ${BASEDIR}/hybrid.yaml"
else
    sed -e "s|/path/to/smash|${SMASH_EXECUTABLE}|" \
        -e "s|/path/to/vHLLE|${VHLLE_EXECUTABLE}|" \
        -e "s|/path/to/hadron-sampler|${SAMPLER_EXECUTABLE}|" \
        configs/predef_configs/config_TEST.yaml > hybrid.yaml
    echo "Wrote ${BASEDIR}/hybrid.yaml"
fi
if "${BASEDIR}/Hybrid-handler" 'do' -c hybrid.yaml --id Test_Run; then
    echo "--- Test run succeeded: the Hybrid-handler is ready to be used ---"
else
    echo "--- Test run FAILED, see the output above ---" >&2
    exit 1
fi
