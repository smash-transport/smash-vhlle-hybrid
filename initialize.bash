#!/usr/bin/env bash
#===================================================
#
#    Copyright (c) 2026
#      Hybrid-handler Team
#
#    GNU General Public License (GPLv3 or later)
#
#===================================================

set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SMASH_VERSION="3.4.2"
SAMPLER_VERSION="3.4"
PYTHIA_VERSION="8316"
EIGEN_VERSION="3.3.9"
NPROCESS="${NPROCESS:-4}"

cd "${BASEDIR}"
echo "installation directory is ${BASEDIR}"
echo "FRAMEWORK_ROOT=${BASEDIR}" > "${BASEDIR}/framework.env"
echo "Wrote framework.env with FRAMEWORK_ROOT=${BASEDIR}"

# Clone a repository (if missing) and check out a ref (fetching tags in case the clone is old).
clone_and_checkout() {
    local url=$1 dir=$2 ref=${3:-}
    if [[ ! -d "${dir}/.git" ]]; then
        git clone "${url}" "${dir}"
    else
        git -C "${dir}" fetch --tags --quiet
    fi
    if [[ -n "${ref}" ]]; then
        git -C "${dir}" checkout "${ref}"
    fi
}

# ---------------------------------------------------------------- compiler for vHLLE
# vHLLE needs OpenMP. On macOS Apple clang (what 'g++' is there) does not support -fopenmp,
# hence use Homebrew's GCC. Everything else (Pythia, SMASH, sampler) builds with Apple clang.
VHLLE_MAKE_ARGS=()
if [[ "$(uname)" == "Darwin" ]]; then
    if ! command -v brew > /dev/null; then
        echo "Homebrew is required on macOS (needed: gcc gsl cmake wget root)." >&2
        exit 1
    fi
    BREW_PREFIX="$(brew --prefix)"
    GXX=""
    for candidate in "${BREW_PREFIX}"/bin/g++-[0-9]*; do
        [[ -x "${candidate}" ]] && GXX="${candidate}"   # glob is sorted, so last = newest
    done
    if [[ -z "${GXX}" ]]; then
        echo "Homebrew GCC not found. Install it with: brew install gcc" >&2
        exit 1
    fi
    if [[ ! -d "${BREW_PREFIX}/opt/gsl" ]]; then
        echo "GSL not found. Install it with: brew install gsl" >&2
        exit 1
    fi
    OPT="-O3 -flto=auto -fno-math-errno -fopenmp"
    VHLLE_MAKE_ARGS=(
        "CXX=${GXX}" "LD=${GXX}"
        "CXXFLAGS=-Wall ${OPT} -mcpu=native -I${BREW_PREFIX}/include"
        "LDFLAGS=${OPT} -mcpu=native -L${BREW_PREFIX}/lib"
    )
fi

# ---------------------------------------------------------------- vHLLE
clone_and_checkout https://github.com/yukarpenko/vhlle.git vhlle
make -C vhlle -j"${NPROCESS}" "${VHLLE_MAKE_ARGS[@]}"

# ---------------------------------------------------------------- EoS tables
clone_and_checkout https://github.com/yukarpenko/vhlle_params.git vhlle_params
# Symlinks in the framework folder (relative to it, -n avoids nesting if they exist)
ln -sfn vhlle_params/eos eos
ln -sfn vhlle_params/tables tables

# ---------------------------------------------------------------- Pythia
if [[ ! -f "pythia${PYTHIA_VERSION}/lib/libpythia8.a" && ! -f "pythia${PYTHIA_VERSION}/lib/libpythia8.dylib" \
    && ! -f "pythia${PYTHIA_VERSION}/lib/libpythia8.so" ]]; then
    if [[ ! -d "pythia${PYTHIA_VERSION}" ]]; then
        curl -fL -o "pythia${PYTHIA_VERSION}.tgz" "https://pythia.org/releases/pythia83/pythia${PYTHIA_VERSION}.tgz"
        tar xf "pythia${PYTHIA_VERSION}.tgz"
        rm "pythia${PYTHIA_VERSION}.tgz"
    fi
    (cd "pythia${PYTHIA_VERSION}" && ./configure --cxx-common='-std=c++17 -O3 -fPIC -pthread' && make -j"${NPROCESS}")
else
    echo "Pythia already built, skipping."
fi
PYTHIA_CONFIG="${BASEDIR}/pythia${PYTHIA_VERSION}/bin/pythia8-config"

# ---------------------------------------------------------------- Eigen (header only)
if [[ ! -d "eigen-${EIGEN_VERSION}" ]]; then
    curl -fL -o "eigen-${EIGEN_VERSION}.tar.gz" \
        "https://gitlab.com/libeigen/eigen/-/archive/${EIGEN_VERSION}/eigen-${EIGEN_VERSION}.tar.gz"
    tar xf "eigen-${EIGEN_VERSION}.tar.gz"
    rm "eigen-${EIGEN_VERSION}.tar.gz"
fi

# ---------------------------------------------------------------- SMASH
clone_and_checkout https://github.com/smash-transport/smash.git smash "SMASH-${SMASH_VERSION}"
mkdir -p smash/build
(
    cd smash/build
    cmake .. \
        -DCMAKE_PREFIX_PATH="${BASEDIR}/eigen-${EIGEN_VERSION}/" \
        -DPythia_CONFIG_EXECUTABLE="${PYTHIA_CONFIG}" \
        -DCMAKE_INSTALL_PREFIX="${BASEDIR}/smash-install"
    make -j"${NPROCESS}"
    make install
)

# ---------------------------------------------------------------- SMASH-hadron-sampler
clone_and_checkout https://github.com/smash-transport/smash-hadron-sampler.git smash-hadron-sampler \
    "SMASH-hadron-sampler-${SAMPLER_VERSION}"
export SMASH_DIR="${BASEDIR}/smash"
cp -r "${SMASH_DIR}/cmake" smash-hadron-sampler/
mkdir -p smash-hadron-sampler/build
(
    cd smash-hadron-sampler/build
    cmake .. \
        -DCMAKE_PREFIX_PATH="${BASEDIR}/smash-install/" \
        -DPythia_CONFIG_EXECUTABLE="${PYTHIA_CONFIG}"
    make -j"${NPROCESS}"
)

echo "--- Initialization of the hybrid model is finished ---"
