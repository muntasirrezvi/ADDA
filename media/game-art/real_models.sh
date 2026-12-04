#!/usr/bin/env bash
# Downloads the real 3D models used by real_entrance.py into models/real/ (not kept in git).
# All are CC-BY-4.0 from Sketchfab, copied in public GitHub repos; credits are in the app (Settings → Credits)
# and in each folder's license.txt:
#   audi_r8  "2021 Audi R8 V10 Performance Quattro" by supercarmodels
#   cheetah  "Cheetah running" by AVINAS
#   md500    "MD-500 Defender Helicopter" by Duane's Mind
#   yacht    "Yacht" by Sergei
#   fa18     "F/A18 C Hornet - fighter jet" by waelXcm
#   falcon9  "Falcon 9 SpaceX rocket" by artemycz
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p models/real
get() {
  local name=$1 repo=$2 path=$3
  [ -f "models/real/$name/license.txt" ] && return
  local d; d=$(mktemp -d)
  git clone -q --filter=blob:none --no-checkout --depth 1 --sparse "https://github.com/$repo" "$d"
  git -C "$d" sparse-checkout set --no-cone "/$path/"
  git -C "$d" checkout -q
  mkdir -p "models/real/$name"
  cp -r "$d/$path/." "models/real/$name/"
  rm -rf "$d" "models/real/$name/"*.blend
  echo "$name: $(du -sh "models/real/$name" | cut -f1)"
}
get audi_r8 anvnh/auto_showroom client/public/3d/audi_r8_2021
get cheetah siddhantpallod/Self-Designed-App-VR assets/3dmodels/cheetah
get md500 mic79/vivido-design webxr/GTAVR/assets/md-500_defender_helicopter
get yacht codingweb123/project-group-03 src/public/models/yacht-1
get fa18 JuanTriana27/Tienda-Aviones models/GLTF/avion6
get falcon9 phj-999/myprofromgitlab public/models_for_rocketshuttle/falcon_9_spacex_rocket
