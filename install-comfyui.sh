#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install ComfyUI and models These versions are from Comfy so non-GGUF
## https://huggingface.co/calcuis/models has GGUF versions and includes workflows too
##
## Working models as of August 2025 the latest for each vendor
## no-e4m3 means that only fp16 models are loaded
## default means that fp8-e4m3 models are loaded but run in default fp16 mode saving disk
##
## Qwen-Image: Relistic with text in image
## WAN2.2 FLF22V, 14b_{i,t,flf}2v.no-e4m3
## Flux.1 Kontext[dev] - Image - no-e4m3 works
## Alibaba Wan2.2. ti2v 5b default,
## HiDream E1.1. Image Editing - default Works
## Omnigen2 - .no-e4m3 works text to image
## nVidia Cosmos-Predict2: Video2world 2B,14B (i2v) works with oob i2v 2b,14b (works oob)
## Ace Step: Audio generation. Works Oob
##
## broken
## HiDream I1 - Text to Image. works oob, no fp8 - runs but get blobs and no output
## Wan2.1-VACE Alibaba Tongyi Video Editing  - obsolete by Wan2.2 fun
## Hunyuan3D 2.0  - Not needed and split_files are non standard
## Hunyuan Image2Video - Was working with gguf and hunyuan not clear if needed
## LTX-Video
## LuminaImage 2.0
##
## GGUF support (not used)
## These take a different approach. Use Clacuis repo
## The files are at the top and can be placed. They have json as well so
## do not need to do workflow downloads
## Not clear the performance different but GGUFs allow much more compressed models
## like IQs and Q4, but these tend to be very very slow too.
##
## @author Rich Tong
## @returns 0 on success

set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

DOWNLOAD="${DOWNLOAD:-true}"
DRY_RUN="${DRY_RUN:-false}"
FORCE="${FORCE:-false}"
DISK_MAX="${DISK_MAX:-80}"
# note do not use ~/Documents as iCloud Sync works there
COMFYUI_PATH="${COMFYUI_PATH:-"$HOME/ComfyUI"}"
# if you have workflows you want checked in change here
COMFYUI_WORKSPACE="${COMFYUI_WORKSPACE:-"$WS_DIR/git/src/res/tne-comfyui-workflows/workflows"}"
COMFYUI_WORKSPACE_DEST="${COMFYUI_WORKSPACE_DEST:-"$COMFYUI_PATH/user/default/workflows"}"

OPTIND=1
while getopts "hdvgnm:f" opt; do
	case "$opt" in
	h)
		cat <<EOF
Installs ComfyUI
usage: $SCRIPTNAME [ flags ]
flags:
	-h help
	-d $($DEBUGGING && echo "no ")debugging
	-v $($VERBOSE && echo "not ")verbose
	-g $($DOWNLOAD && echo "echo direct " || echo "moved ") file download
	-n $($DRY_RUN && echo "no ")dry run
	-m Maximum disk to use (default: $DISK_MAX%)
	-f $($FORCE && echo "no ")force even $DISK_MAX% used
EOF

		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	g)
		DOWNLOAD="$($DOWNLOAD && echo false || echo true)"
		export DOWNLOAD
		;;
	n)
		DRY_RUN="$($DRY_RUN && echo false || echo true)"
		;;
	m)
		DISK_MAX="$OPTARG"
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh

if in_os windows; then
	download_url_open "https://download.comfy.org/windows/nsis/x64"
else
	# https://comfyorg.notion.site/ComfyUI-Desktop-User-Guide-1146d73d365080a49058e8d629772f0a#1486d73d3650800089f3fca8e5c94203
	# download_url_open "https://download.comfy.org/mac/dmg/arm64"
	brew install comfyui
fi

# ["hunyuan-video-t2v-720p-q8_0.gguf"]=models/unet   # quarter precision
if ! $DOWNLOAD; then
	log_exit "No downloads"
fi

if [[ -d $COMFYUI_WORKSPACE ]] && [[ ! -e $COMFYUI_WORKSPACE_DEST ]]; then
	log_verbose "Setting default workspace to $COMFYUI_WORKSPACE"
	ln -s "$COMFYUI_WORKSPACE" "$COMFYUI_WORKSPACE_DEST"
fi

# given a download url, show where it should go
declare WORKFLOW+=(

	# Qwen Image with correct spellings! Text to image
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/image_qwen_image.json

	# https://blog.comfy.org/p/wan22-flf2v-comfyui-native-support
	# Alibaba WAN 2.2 First and last frame to Video
	# this uses fp8-e43m so we need to use the fp16 and a default calcuation so
	# this dosn't work but we download anyway
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_flf2v.json

	# Download Flux.1 Krea Dev workflow - more realistic
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/flux1_krea_dev.json

	# hidream e1.1 - requires default hack for Mac
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/hidream_e1_1.json

	# Omnigen2
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/image_omnigen2_image_edit.json

	# https://blog.comfy.org/p/flux1-krea-dev-lands-on-comfyui-on this neews a
	# fp16 ain default mode so you eed the no-e4m3
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/flux1_krea_dev.json

	# https://blog.comfy.org/p/wan22-memory-optimization
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_5B_ti2v.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_t2v.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_i2v.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_fun_control.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_fun_inpaint.json

	# https://docs.comfy.org/tutorials/image/cosmos/cosmos-predict2-t2i
	https://raw.githubusercontent.com/Comfy-Org/example_workflows/refs/heads/image/cosmos/predict2/cosmos_predict2_2B_t2i.json
	https://raw.githubusercontent.com/Comfy-Org/example_workflows/refs/heads/image/cosmos/predict2/cosmos_predict2_14B_t2i.json

	# Kontext Dev - Better than Flux1. dev
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/flux_kontext_dev_grouped.json

	# https://blog.comfy.org/p/wan21-vace-native-support-and-ace now obsolete
	# with wan2.2 shipping
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_14B_flf2v.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_14B_ref2v.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_14B_t2v.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_14B_v2v.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_flf2v.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_inpainting.json
	# https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan_vace_outpainting.json

	# https://docs.comfy.org/tutorials/audio/ace-step/ace-step-v1
	https://raw.githubusercontent.com/Comfy-Org/example_workflows/main/audio/ace-step/ace_step_1_t2m.json

	# Hunyuan3D 2mv Workflow
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/3d_hunyuan3d_image_to_model.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/3d_hunyuan3d_multiview_to_model.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/3d_hunyuan3d_multiview_to_model_turbo.json

	# https://docs.comfy.org/tutorials/image/hidream/hidream-i1 -- needs default haack
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/video_wan2_2_14B_fun_inpaint.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/hidream_i1_full.json
	https://raw.githubusercontent.com/Comfy-Org/workflow_templates/refs/heads/main/templates/hidream_i1_dev.json

	# https://blog.comfy.org/p/hunyuan-image2video-day-1-support
	# https://docs.comfy.org/tutorials/video/hunyuan-video
	https://comfyanonymous.github.io/ComfyUI_examples/hunyuan_video/hunyuan_video_text_to_video.json
	# GGUF version
	https://.io/ComfyUI_examples/hunyuan_video/hunyuan_video_text_to_video.json

	# obsolete
	# https://comfyui-wiki.com/en/tutorial/advanced/deepseek-Janus-Pro-workflow
	# https://stable-diffusion-art.com/wp-content/uploads/2025/02/lumina-image-2.json
)

for wf in "${WORKFLOW[@]}"; do
	log_verbose "downloading $wf to $COMFYUI_WORKSPACE_DEST"
	download_url "$wf" "/$COMFYUI_WORKSPACE_DEST/$(basename "$wf")" "$COMFYUI_WORKSPACE_DEST"
done

# https://comfyui-wiki.com/en/tutorial/advanced/flux1-comfyui-guide-workflow-and-examples
declare -A HF_REPO+=(
	# https://blog.comfy.org/p/qwen-image-in-comfyui-new-era-of
	["qwen_image_fp8_e4m3fn.safetensors"]=Comfy-Org/Qwen-Image_ComfyUI
	["qwen_2.5_vl_7b_fp8_scaled.safetensors"]=Comfy-Org/Qwen-Image_ComfyUI
	["qwen_image_vae.safetensors"]=Comfy-Org/Qwen-Image_ComfyUI

	# https://blog.comfy.org/p/wan22-flf2v-comfyui-native-support
	[wan2.2_ti2v_5B_fp16.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[wan2.2_vae.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[umt5_xxl_fp8_e4m3fn_scaled.safetensors]=Comfy-Org/Wan_2.1_ComfyUI_repackaged

	[wan2.2_i2v_high_noise_14B_fp16.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[wan2.2_i2v_low_noise_14B_fp16.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[wan_2.1_vae.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[wan2.2_t2v_high_noise_14B_fp16.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged
	[wan2.2_t2v_low_noise_14B_fp16.safetensors]=Comfy-Org/Wan_2.2_ComfyUI_Repackaged

	# https://blog.comfy.org/p/flux1-krea-dev-lands-on-comfyui-on
	# ["flux1-krea-dev_fp8.safetensors"]=Comfy-Org/FLUX.1-Krea-dev_ComfyUI
	["flux1-krea-dev.safetensors"]=black-forest-labs/FLUX.1-Krea-dev # fp16
	[clip_l.safetensors]=comfyanonymous/flux_text_encoders
	[t5xxl_fp16.safetensors]=comfyanonymous/flux_text_encoders
	[ae.safetensors]=Comfy-Org/Lumina_Image_2.0_Repackaged

	# https://blog.comfy.org/p/comfyui-hidream-e11-native-support
	["hidream_e1_1_bf16.safetensors"]=Comfy-Org/HiDream-I1_ComfyUI

	# https://blog.comfy.org/p/hidream-i1-native-support-in-comfyui
	["hidream_i1_full_fp8.safetensors"]=Comfy-Org/HiDream-I1_ComfyUI
	# ["hidream_i1_full_fp16.safetensors"]=Comfy-Org/HiDream-I1_ComfyUI
	[clip_l_hidream.safetensors]=Comfy-Org/HiDream-I1_ComfyUI
	[clip_g_hidream.safetensors]=Comfy-Org/HiDream-I1_ComfyUI
	[t5xxl_fp8_e4m3fn_scaled.safetensors]=Comfy-Org/HiDream-I1_ComfyUI
	[llama_3.1_8b_instruct_fp8_scaled.safetensors]=Comfy-Org/HiDream-I1_ComfyUI
	[ae.safetensors]=Comfy-Org/HiDream-I1_ComfyUI

	# Omnigen2_ComfyUI_repackaged
	# https://docs.comfy.org/tutorials/image/omnigen/omnigen2
	[omnigen2_fp16.safetensors]=Comfy-Org/Omnigen2_ComfyUI_repackaged
	[ae.safetensors]=Comfy-Org/Lumina_Image_2.0_Repackaged
	[qwen_2.5_vl_fp16.safetensors]=Comfy-Org/Omnigen2_ComfyUI_repackaged

	# https://blog.comfy.org/p/wan22-flf2v-comfyui-native-support with fp16
	# download and default

	# https://docs.comfy.org/tutorials/video/cosmos/cosmos-predict2-video2world
	["cosmos_predict2_14B_video2world_720p_16fps.safetensors"]=Comfy-Org/Cosmos_Predict2_repackaged
	["cosmos_predict2_2B_video2world_480p_16fps.safetensors"]=Comfy-Org/Cosmos_Predict2_repackaged
	["cosmos_predict2_2B_t2i.safetensors"]=Comfy-Org/Cosmos_Predict2_repackaged
	["cosmos_predict2_14B_t2i.safetensors"]=Comfy-Org/Cosmos_Predict2_repackaged
	# use clacuis instead because it is at the root
	# this is a wekaness of the system either the file is at the root of the
	# hf.co repo or it is in ./split_files
	# ["oldt5_xxl_fp8_e4m3fn_scaled.safetensors"]=comfyanonymous/cosmos_1.0_text_encoder_and_VAE_ComfyUI
	# https://huggingface.co/calcuis/pig/blob/main/README.md?code=true#L96
	["oldt5_xxl_fp8_e4m3fn_scaled.safetensors"]=chatpig/encoder
	["wan_2.1_vae.safetensors"]=Comfy-Org/Wan_2.1_ComfyUI_repackaged

	# https://docs.comfy.org/tutorials/audio/ace-step/ace-step-v1
	["ace_step_v1_3.5b.safetensors"]=Comfy-Org/ACE-Step_ComfyUI_repackaged

	# Alibaba Hunyuan Video GGUF -- this works from March but slower
	# ["clip_l.safetensors"]="calcuis/hunyuan-gguf"
	# ["hunyuan_video_vae_bf16.safetensors"]="calcuis/hunyuan-gguf"
	# ["hunyuan-video-t2v-720p-bf16.gguf"]="calcuis/hunyuan-gguf"
	# ["hunyuan-video-t2v-720p-q4_0.gguf"]="calcuis/hunyuan-gguf"  # this is very slow do not use
	# ["hunyuan-video-t2v-720p-q8_0.gguf"]="calcuis/hunyuan-gguf"
	# ["llava_llama3_fp8_scaled.safetensors"]="calcuis/hunyuan-gguf"
	# ["workflow-hunyuan-gguf.json"]="calcuis/hunyuan-gguf"

	# Alibaba Hunyuan non-GF with BF16
	# Already copied in the above but need to be in ./text_encoders
	["clip_l.safetensors"]="Comfy-Org/HunyuanVideo_repackaged"
	["hunyuan_video_image_to_video_720p_bf16.safetensors"]="Comfy-Org/HunyuanVideo_repackaged" # v2 model concat (more true to original image)
	["hunyuan_video_t2v_720p_bf16.safetensors"]="Comfy-Org/HunyuanVideo_repackaged"            # v1 model
	["hunyuan_video_v2_replace_image_to_video_720p_bf16.safetensors"]="Comfy-Org/HunyuanVideo_repackaged"
	["llava_llama3_fp8_scaled.safetensors"]="Comfy-Org/HunyuanVideo_repackaged"
	["llava_llama3_vision.safetensors"]="Comfy-Org/HunyuanVideo_repackaged" # hunyuan image to video models

	# Deepseek Janus Pro
	# ["Janus-Pro-1B"]="deepseek-ai/Janus-Pro-1B"
	# ["Janus-Pro-7B"]="deepseek-ai/Janus-Pro-7B"

	# Alibaba Wan 2.1  # replaced by VACE
	# ["clip_vision_h.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["umt5_xxl_fp16.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["umt5_xxl_fp8_e4m3fn_scaled.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["wan_2.1_vae.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["wan2.1_i2v_480p_14B_fp16.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["wan2.1_i2v_720p_14B_fp16.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"
	# ["wan2.1_t2v_1.3B_fp16.safetensors"]="Comfy-Org/Wan_2.1_ComfyUI_repackaged"

	# https://comfyui-wiki.com/en/tutorial/advanced/lumina-image-2
	# ["lumina_2.safetensors"]=Comfy-Org/Lumina_Image_2.0_Repackaged

	# Flux.1-dev retain for compatibility replaced by Kontext but this is not
	# working on Mac
	# ["flux1-dev-fp8.safetensors"]=Comfy-Org/flux1-dev
	# ["flux1-schnell-fp8.safetensors"]=Comfy-Org/flux1-schnell # poor quality

)

# by default for a key in HF_REPO, we assume [default] source is root of the
# hf.co which means typically for non standard SRC which is split_files it
# goes into the default HF_DEST this works since split_files is symlinked to
# ./models.
# for non standard destinations, there are taken from the root of HF_REPO
# And the default destiation is [default] the root of COMFYUI_PATH
# if it is not going into the root, then where
# so all of these are for files at the root of HF_REPO and it tells you where
# they go
# this works because if HF_DEST[foo] returns null and the path is formed
# correctly

declare -A HF_DEST+=(

	[clip_l.safetensors]=model/text_encoders
	[t5xxl_fp16.safetensors]=models/text_encoders
	[ae.safetensors]=models/vae

	["flux1-krea-dev.safetensors"]=models/diffusion_models # fp16

	# cosmos location
	["cosmos_predict2_14B_video2world_720p_16fps.safetensors"]=models/diffusion_models
	["cosmos_predict2_2B_video2world_480p_16fps.safetensors"]=models/diffusion_models
	["cosmos_predict2_14B_t2i.safetensors"]=models/diffusion_models
	["oldt5_xxl_fp8_e4m3fn_scaled.safetensors"]=models/text_encoders
	["cosmos_predict2_2B_t2i.safetensors"]=models/diffusion_models
	["cosmos_predict2_14B_t2i.safetensors"]=models/diffusion_models

	# common for gguf and for bf16 hunayun video
	# ["clip_l.safetensors"]=models/clip
	# ["llava_llama3_fp8_scaled.safetensors"]=models/clip
	# ["hunyuan_video_vae_bf16.safetensors"]=models/vae

	# ["hunyuan-video-t2v-720p-q4_k_m.gguf"]=models/models/unet # quantized doesn't
	# ["hunyuan-video-t2v-720p-bf16.gguf"]=models/unet             # gguf version
	# ["hunyuan-video-t2v-720p-q8_0.gguf"]=models/unet             # good tradeoff 8-bit
	# ["hunyuan-video-t2v-720p-q4_0.gguf"]=models/unet             # haven't tested
	# ["hunyuan-video-t2v-720p-bf16.gguf"]=models/diffusion_models # the original floating point 16-bit

	# original hunyuan
	# ["clip_l.safetensors"]=models/clip
	# ["clip_vision_h.safetensors"]=models/"clip_vision"
	# ["hunyuan_video_image_to_video_720p_bf16.safetensors"]=models/diffusion_models
	# ["hunyuan_video_t2v_720p_bf16.safetensors"]=models/diffusion_models
	# ["hunyuan_video_v2_replace_image_to_video_720p_bf16.safetensors"]=models/diffusion_models
	# ["hunyuan_video_vae_bf16.safetensors"]=models/vae
	# ["llava_llama3_fp8_scaled.safetensors"]=models/clip
	# ["llava_llama3_vision.safetensors"]=models/"clip_vision"
	# # ["umt5_xxl_fp16.safetensors"]=models/"text_encoders"
	# # ["umt5_xxl_fp8_e4m3fn_scaled.safetensors"]=models/"text_encoders"
	# ["wan_2.1_vae.safetensors"]=models/"vae"
	# ["wan2.1_i2v_480p_14B_fp16.safetensors"]=models/"diffusion_models"
	# ["wan2.1_i2v_720p_14B_fp16.safetensors"]=models/"diffusion_models"
	# ["wan2.1_t2v_1.3B_fp16.safetensors"]=models/"diffusion_models"

	# Lumina 2
	# ["lumina_2.safetensors"]=models/checkpoints

	# Flux goes into checkpoints
	# ["flux1-dev-fp8.safetensors"]=models/checkpoints
	# ["flux1-schnell-fp8.safetensors"]=models/checkpoints

)

# The source and destination if the source if split_files it goes into
# if the path does not have split_files in it the default destination ./models
# basically put all sources that have split_files in this place
declare -A HF_SRC+=(
	# https://blog.comfy.org/p/qwen-image-in-comfyui-new-era-of
	["qwen_image_fp8_e4m3fn.safetensors"]=split_files/diffusion_models
	["qwen_2.5_vl_7b_fp8_scaled.safetensors"]=split_files/text_encoders
	["qwen_image_vae.safetensors"]=split_files/vae

	# https://blog.comfy.org/p/wan22-flf2v-comfyui-native-support
	[wan2.2_ti2v_5B_fp16.safetensors]=split_files/diffusion_models
	[umt5_xxl_fp8_e4m3fn_scaled.safetensors]=split_files/text_encoders
	[wan2.2_vae.safetensors]=split_files/vae
	[wan2.2_i2v_high_noise_14B_fp16.safetensors]=split_files/diffusion_models
	[wan2.2_i2v_low_noise_14B_fp16.safetensors]=split_files/diffusion_models
	[wan2.2_t2v_high_noise_14B_fp16.safetensors]=split_files/diffusion_models
	[wan2.2_t2v_low_noise_14B_fp16.safetensors]=split_files/diffusion_models
	["wan_2.1_vae.safetensors"]=split_files/vae

	# Hidream e1.1 and i1
	["ae.safetensors"]=split_files/vae
	["clip_g_hidream.safetensors"]=split_files/text_encoders
	["clip_l_hidream.safetensors"]=split_files/text_encoders
	["hidream_e1_1_bf16.safetensors"]=split_files/diffusion_models
	# ["hidream_i1_dev_fp8.safetensors"]=split_files/diffusion_models
	["hidream_i1_full_fp16.safetensors"]=split_files/diffusion_models
	["hidream_i1_full_fp8.safetensors"]=split_files/diffusion_models
	# ["hidream_i1_full_fp8.safetensors"]=split_files/diffusion_models
	["llama_3.1_8b_instruct_fp8_scaled.safetensors"]=split_files/text_encoders
	[ae.safetensors]=split_files/vae
	[clip_g_hidream.safetensors]=split_files/text_encoders
	[clip_l_hidream.safetensors]=split_files/text_encoders
	[t5xxl_fp8_e4m3fn_scaled.safetensors]=split_files/text_encoders

	# OmniGen2
	[omnigen2_fp16.safetensors]=split_files/diffusion_models
	[ae.safetensors]=split_files/vae
	[qwen_2.5_vl_fp16.safetensors]=split_files/text_encoders

	# ACE Step -  all_in_one is an alias for checkpoint
	["ace_step_v1_3.5b.safetensors"]=all_in_one

	# alibaba wan2.1 -- obsolete
	# ["clip_vision_h.safetensors"]="split_files/clip_vision"
	# ["umt5_xxl_fp16.safetensors"]="split_files/text_encoders"
	# ["umt5_xxl_fp8_e4m3fn_scaled.safetensors"]="split_files/text_encoders"
	# ["wan_2.1_vae.safetensors"]="split_files/vae"
	# ["wan2.1_i2v_480p_14B_fp16.safetensors"]="split_files/diffusion_models"
	# ["wan2.1_i2v_720p_14B_fp16.safetensors"]="split_files/diffusion_models"
	# ["wan2.1_t2v_1.3B_fp16.safetensors"]="split_files/diffusion_models"

	# Alibaba Hunyuqn
	# ["clip_l.safetensors"]=split_files/text_encoders
	# ["hunyuan_video_image_to_video_720p_bf16.safetensors"]=split_files/diffusion_models
	# ["hunyuan_video_t2v_720p_bf16.safetensors"]=split_files/diffusion_models
	# ["hunyuan_video_v2_replace_image_to_video_720p_bf16.safetensors"]=split_files/diffusion_models
	# ["hunyuan_video_vae_bf16.safetensors"]=split_files/vae
	# ["llava_llama3_fp8_scaled.safetensors"]="split_files/text_encoders"
	# ["llava_llama3_vision.safetensors"]="split_files/clip_vision"

	# Deepseek Janus
	# ["Janus-Pro-1B"]="Janus-Pro/Janus-Pro-1B"
	# ["Janus-Pro-7B"]="Janus-Pro/Janus-Pro-7B"

)

# do not handle this anymore as its not standard
# do not download a file but an entire directory
# declare -A HF_WHOLE_REPO+=(
# ["Janus-Pro-1B"]=true
# ["Janus-Pro-7B"]=true
# )

# so we don't have to destination hack need these two symlinks
log_verbose "split_files symlinks to models"
declare -A COMFY_LINK+=(
	[split_files]=models
	[all_in_one]=models/checkpoints
)

for link in "${!COMFY_LINK[@]}"; do
	if [[ ! -e $COMFYUI_PATH/$link ]]; then
		log_verbose "creating $link symlink to ${COMFY_LINK[$link]}"
		ln -sr "$COMFYUI_PATH/${COMFY_LINK[$link]}" "$COMFYUI_PATH/$link"
	fi
done

for model in "${!HF_REPO[@]}"; do
	# do not quote the HF_SRC and HF_DIR references it will pick up
	# which everyone is availablehttps://comfyui-wiki.com/en/tutorial/advanced/lumina-image-2
	# if [[ -v HF_WHOLE_REPO[$model] ]]; then
	# download whole repo no need for file path
	# at the source
	# model=
	# fi

	DISK_USED="$(util_disk_used)"
	if ((DISK_USED > DISK_MAX)) && ! $FORCE; then
		log_verbose "disk too full not downloading"
		break
	fi

	# note huggingface-cli is resumable and caches so we don't have to check if
	# the file exists
	# if it is not split_files then it goes into the models directory
	# the :- syntax means if the variable not found just make it null string
	log_verbose "model=$model hf_repo=${HF_REPO[$model]} src=${HF_SRC[$model]:-} dest=${HF_DEST[$model]:-none}"

	# this works because if SRC or DEST a zero then it default to the path
	DEST="$COMFYUI_PATH/${HF_DEST[$model]:-}"

	SRC="$model"
	if [[ -v HF_SRC[$model] ]]; then
		# there is an HF_SRC path so add it
		SRC="${HF_SRC[$model]}/$SRC"
	fi

	# the destination is at the dest root plus the src path
	log_verbose "checking $DEST/$SRC exists"
	if [[ -e $DEST/$SRC ]]; then
		log_verbose "$DEST/$SRC exists not overwriting"
		continue
	fi

	log_verbose hf download "${HF_REPO[$model]}" "$SRC" --local-dir "$DEST"
	if ! $DRY_RUN; then
		# if $dest is null, it just copies the whole repo which we want for
		# whole repo
		#shellcheck disable=SC2086
		hf download "${HF_REPO[$model]}" "$SRC" --local-dir "$DEST"
	fi

done

# https://comfyui-wiki.com/en/tutorial/advanced/deepseek-Janus-Pro-workflow
# for url in "${!DIRECT_DEST[@]}"; do
# 	dest="$COMFYUI_PATH/${DIRECT_DEST[$url]}"
# 	log_verbose "download_url $url $dest"
# 	if [[ -e $dest ]]; then
# 		log_verbose "$dest exists not overwriting"
# 	fi
# 	download_url "$url" "$COMFYUI_PATH/${DIRECT_DEST[$url]}"
# done

# log_verbose "To finish Janus Pro Installation, download the Janus Pro Node in ComfyUI Manager"
# log_verbose "Get the Hidream I1 Workflow from the ComfyUI Workflow Templates"
