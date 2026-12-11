#!/usr/bin/env bash
set -eo pipefail

if [[ $# -ne 4 ]]; then
    echo "Usage: bash build.sh ANDROID_SOURCE PYTHON2_BIN_DIR CWM_IMAGE OUTPUT_IMAGE" >&2
    exit 2
fi

source_tree="$(realpath "$1")"
python_bin="$(realpath "$2")"
cwm_image="$(realpath "$3")"
output_image="$(realpath "$4")"
repo_dir="$(dirname "$(realpath "$0")")"
cd "$source_tree"
export PATH="$python_bin:/usr/local/bin:/usr/bin:/bin"
export ALLOW_MISSING_DEPENDENCIES=true
export LANG=C.UTF-8
source build/envsetup.sh
lunch omni_BB-eng
m -j8 recoveryimage

bash "$repo_dir/pack-legacy.sh" "$source_tree" "$cwm_image" "$output_image"
