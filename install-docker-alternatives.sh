#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install Docker alternatives: OrbStack, Lima, Colima, Podman, etc.
## https://orbstack.dev/
## https://podman.io/getting-started/installation
## https://blog.mornati.net/lima-vm-docker-desktop-alternative-for-macosx
## https://github.com/lima-vm/lima
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
# do not need To enable compatibility with bashdb instead of set -e
# https://marketplace.visualstudio.com/items?itemName=rogalmic.bash-debug
# trap 'exit $?' ERR
OPTIND=1
export FLAGS="${FLAGS:-""}"
ORBSTACK="${ORBSTACK:-true}"
QEMU="${QEMU:-false}"
PODMAN="${PODMAN:-false}"
MULTIPASS="${MULTIPASS:-false}"
LIMA="${LIMA:-true}"
COLIMA="${COLIMA:-false}"
COLIMA_STABLE="${COLIMA_STABLE:-false}"
KUBERNETES="${KUBERNETES:-false}"
RANCHER="${RANCHER:-false}"
UTM="${UTM:-true}"
KRUNVM="${KRUNVM:-false}"
INCUS="${INCUS:-false}"
APPLE_CONTAINER="${APPLE_CONTAINER:-true}"

DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
while getopts "hdvoqpmclsrkuxia" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Docker alternatives and running Linux on Mac
				- OrbStack is a fast, lightweight Docker Desktop replacement (recommended default)
				- Lima is a Linux VM manager with containerd/nerdctl support
				- Colima uses Lima to emulate docker exactly
				- Podman is Redhat's CLI replacement for docker (not recommended on Mac)
				- Multipass is Ubuntu virtual machines for bare metal
				- Rancher Desktop is a graphical replacement for Docker Desktop
				- UTM is a wrapper around QEMU for full Virtual Machines
				- Krunvm runs microVMs (sub second startup vs others) like AWS Lambdas
				- Incus is a fork of LXD for running containers (both app and system containers)

				usage: $SCRIPTNAME [ flags ]
				flags:
					   -h help
					   -d $($DEBUGGING || echo "no ")debuggging
					   -v $($VERBOSE || echo "no ")verbose
					   -o OrbStack $($ORBSTACK && echo "not ")installed (default)
					   -q QEMU $($QEMU && echo "not ")installed
					   -p Podman $($PODMAN && echo "not ")installed
					   -m Multipass $($MULTIPASS && echo "not ")installed
					   -l Lima $($LIMA && echo "not ")installed
					   -c Colima $($COLIMA && echo "not ")installed
					   -s Colima $($COLIMA_STABLE && echo dev || echo stable) release installed
					   -k Kubernetes $($KUBERNETES && echo not) installed
					   -r Rancher Desktop $($RANCHER && echo "not ")installed
					   -u UTM Virtual Machine $($UTM && echo "not ")installed
					   -x krunvm MicroVMs from OCI images $($KRUNVM && echo "not ")installed
					   -a Apple Containers $($APPLE_CONTAINER && echo "not ")installed
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		echo "VERBOSE=$VERBOSE"
		;;
	o)
		ORBSTACK="$($ORBSTACK && echo false || echo true)"
		;;
	q)
		QEMU="$($QEMU && echo false || echo true)"
		;;
	m)
		MULTIPASS="$($MULTIPASS && echo false || echo true)"
		;;
	p)
		PODMAN="$($PODMAN && echo false || echo true)"
		;;
	l)
		LIMA="$($LIMA && echo false || echo true)"
		;;
	c)
		COLIMA="$($COLIMA && echo false || echo true)"
		;;
	s)
		COLIMA_STABLE="$($COLIMA_STABLE && echo false || echo true)"
		;;
	r)
		RANCHER="$($RANCHER && echo false || echo true)"
		;;
	k)
		KUBERNETES="$($KUBERNETES && echo false || echo true)"
		;;
	u)
		UTM="$($UTM && echo false || echo true)"
		;;
	x)
		KRUNVM="$($KRUNVM && echo false || echo true)"
		;;
	i)
		INCUS="$($INCUS && echo false || echo true)"
		;;
	a)
		APPLE_CONTAINER="$($APPLE_CONTAINER && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-install.sh lib-util.sh lib-config.sh lib-mac.sh

# https://orbstack.dev/
# OrbStack is a fast, lightweight replacement for Docker Desktop on macOS
# with built-in Linux VM support, Docker and Kubernetes
if $ORBSTACK; then
	log_verbose "Installing OrbStack - fast Docker Desktop replacement"
	cask_install orbstack
	log_verbose "OrbStack installed - it provides docker CLI compatibility automatically"
	log_verbose "Run 'orb' for Linux machines or use 'docker' commands directly"
fi

if $QEMU; then
	log_verbose "Installing QEMU for cross-architecture emulation"
	package_install qemu
fi

if $LIMA; then
	log_verbose "Installing Lima - Linux VM manager"
	# https://github.com/lima-vm/lima
	package_install lima
	log_verbose "Starting default Lima instance"
	if limactl list -q 2>/dev/null | grep -q "^default$"; then
		log_verbose "Lima default instance already exists"
	else
		# limactl start may exit non-zero on first boot due to provisioning
		# timeout even though the VM starts successfully; verify status after
		limactl start --timeout=10m || true
		if ! limactl list 2>/dev/null | grep -q "Running"; then
			log_warning "Lima default instance may not have started correctly"
		fi
	fi

	# https://github.com/lima-vm/lima/blob/master/docs/multi-arch.md
	if $QEMU; then
		log_verbose "Installing cross architecture"
		lima sudo systemctl start containerd
		lima sudo nerdctl run --privileged --rm tonistiigi/binfmt --install all
		for arch in arm64 amd64; do
			lima nerdctl run --platform="$arch" --rm alpine uname -m
		done

		log_verbose "QEMU architectures supported..."
		if $VERBOSE; then
			lima ls -l "/proc/sys/fs/binfmt_misc/qemu*"
		fi
	fi
	# https://github.com/containerd/nerdctl/blob/master/docs/multi-platform.md
	log_verbose "cross platform push"
	log_verbose "lima nerdctl build --platform=amd64,arm64 -t richt/test ."

	if $VERBOSE; then
		lima uname -a
	fi
fi

if $APPLE_CONTAINER; then
	# https://apple.github.io/container/documentation/
	# Apple's native container runtime - in homebrew-core since 2025, requires macOS 26+
	# (no longer needs the mcrich23/formulae tap)
	if [[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]]; then
		brew_install container container-compose
		# --enable-kernel-install avoids interactive prompt in non-TTY context
		container system start --enable-kernel-install
	else
		log_warning "Apple Containers require macOS 26+, skipping (current: $(sw_vers -productVersion))"
	fi
fi

# https://discuss.linuxcontainers.org/t/easy-way-to-try-incus-on-macos-with-colima/21153
if $INCUS; then
	brew_install incus
	brew_install --head colima
	colima start --runtime=incus
	log_verbose "Check the UI on https://localhost:8443"
fi

# https://github.com/abiosoft/colima
#https://github.com/abiosoft/colima/issues/75
if $COLIMA; then
	log_verbose "Installing colima"
	# it is also the command line which we do
	package_install kubectl
	# note that docker has a collision it is a cask which we do not want
	# if you want Docker for mac then you need cask_install
	log_verbose "Installing command line docker"
	brew_install docker
	# log_verbose "linking command line docker could overwrite Docker for Mac"
	# brew link --overwrite docker
	# log_verbose "docker or colima nerdctl to run containers"

	if ! $COLIMA_STABLE; then
		PACKAGE_FLAGS="--head"
	fi
	# shellcheck disable=SC2086
	package_install $PACKAGE_FLAGS colima lima

	# the default
	log_verbose "colima works with docker ps"
	# --runtime docker is the default
	# --vm-type vz uses Apple's Virtualization.framework (faster than QEMU on Apple Silicon)
	COLIMA_FLAGS=(--cpu 4 --memory 16 --disk 100 --vm-type vz)
	if $KUBERNETES; then
		COLIMA_FLAGS+=(--kubernetes)
	fi

	# Check if colima is already running before trying to start
	if colima status &>/dev/null; then
		log_verbose "colima is already running"
	else
		log_verbose "Starting colima with ${COLIMA_FLAGS[*]}"
		if ! colima start "${COLIMA_FLAGS[@]}" 2>/dev/null; then
			log_warning "colima installed but could not start"
		fi
	fi

	if ! colima status &>/dev/null; then
		log_warning "colima is not running, skipping docker/buildx setup"
	else
		log_verbose "Set docker to use colima context"
		log_verbose "To use Docker Desktop run docker context use default"
		docker context use colima

		# Remove stale docker contexts that reference dead Docker Desktop sockets
		for stale_ctx in $(docker context ls --format '{{.Name}}' 2>/dev/null |
			grep -v "^colima$" | grep -v "^default$"); do
			log_verbose "Removing stale docker context: $stale_ctx"
			docker context rm "$stale_ctx" 2>/dev/null || true
		done

		# Remove stale buildx builders that reference dead Docker Desktop sockets
		# docker buildx rm may fail if the referenced socket is dead, so fall back
		# to removing the instance file directly from ~/.docker/buildx/instances/
		for stale_builder in $(docker buildx ls 2>/dev/null |
			grep -E "^[a-z]" | awk '{print $1}' | tr -d '*' |
			grep -v "^colima" | grep -v "^default$"); do
			log_verbose "Removing stale buildx builder: $stale_builder"
			if ! docker buildx rm "$stale_builder" 2>/dev/null; then
				rm -f "$HOME/.docker/buildx/instances/$stale_builder"
			fi
		done

		# Check if colima-buildx already exists (handle * suffix when active)
		if docker buildx ls 2>/dev/null | grep -q "^colima-buildx"; then
			log_verbose "colima-buildx already exists, ensuring it is active"
			docker buildx use colima-buildx
			docker buildx inspect colima-buildx --bootstrap 2>/dev/null ||
				log_warning "colima-buildx bootstrap failed, may need: docker buildx inspect colima-buildx --bootstrap"
		else
			log_verbose "Create buildx instance with 50MB log"
			# https://stackoverflow.com/questions/65819424/is-there-a-way-to-increase-the-log-size-in-docker-when-building-a-container
			docker buildx create --name colima-buildx \
				--driver-opt env.BUILDKIT_STEP_LOG_MAX_SIZE=500000000 --use
		fi

		if $VERBOSE; then
			log_verbose "colima works kubectl using containerd"
			colima start --runtime containerd --profile cd || log_warning "colima containerd profile failed"
			colima delete -f --profile cd 2>/dev/null || true
			log_verbose "cross architecture container for x86"
			# https://github.com/abiosoft/colima/blob/main/environment/vm.go
			# requires: brew install lima-additional-guestagents
			colima start --runtime containerd --arch x86_64 --profile amd64 ||
				log_warning "colima x86_64 profile failed (may need: brew install lima-additional-guestagents)"
			colima delete -f --profile amd64 2>/dev/null || true
			log_verbose "cross architecture for M1"
			colima start --runtime containerd --arch aarch64 --profile arm64 || log_warning "colima arm64 profile failed"
			colima delete -f --profile arm64 2>/dev/null || true
			log_verbose "colima works with kubectl using docker"
			colima start --runtime docker --with-kubernetes --profile k8s --verbose ||
				log_warning "colima k8s profile failed"
			colima delete -f --profile k8s 2>/dev/null || true
		fi

		log_verbose "Enable colima to start on login"
		brew services start colima 2>/dev/null || log_warning "could not enable colima service"
	fi

fi

# should be in .zprofile but put into .zshrc if zsh not used as login shell
if ! config_mark "$(config_profile_nonexportable_zsh)"; then
	if $ORBSTACK; then
		log_verbose "OrbStack provides its own shell integration"
	fi
	if $LIMA; then
		config_add "$(config_profile_nonexportable_zsh)" <<-'EOF'
			command -v limactl >/dev/null && limactl completion zsh > "${fpath[1]}/_limactl"
		EOF
	fi
	if $COLIMA; then
		config_add "$(config_profile_nonexportable_zsh)" <<-'EOF'
			command -v colima >/dev/null && colima completion zsh > "${fpath[1]}/_colima"
		EOF
	fi
fi

if $PODMAN; then
	log_warning "As of Dec 2021 podman does not supported mounted volumes use colima instead"
	package_install podman
	podman machine init --cpu=4 --disk-size=100 --memory=4096
	podman machine start
	if $VERBOSE; then
		podman info
	fi

	# https://mohitgoyal.co/2021/04/26/create-kubernetes-clusters-with-kind-rootless-docker-and-rootless-podman/
	# https://kind.sigs.k8s.io/docs/user/rootless/
	# https://shipit.dev/posts/minikube-vs-kind-vs-k3s.html
	if ! command -v kind >/dev/null; then
		log_verbose "KinD for Kubernetes found"
		log_verbose "export KIND_EXPERIMENTAL_PROVIDER=podman to use Podman"
		if mac_is_arm; then
			log_warning "Podman does not run with Kind as of Dec 2021"
			# https://github.com/containers/podman/issues/11389
			# https://gist.github.com/kaaquist/dab64aeb52a815b935b11c86202761a3
			log_warning "Podman does not work with Docker Compose multiple containers"
		fi
	fi

	# https://docs.podman.io/en/latest/markdown/podman-completion.1.html
	# brew should already install bash completions for lima
	log_verbose "Adding bash completions"
	podman completion -f "/etc/bash_completion.d/podman" bash

	# if zsh is login shell can go into .zprofile but @richtong
	# uses it as non-login so put into .zshrc
	if ! config_mark "$(config_profile_nonexportable_zsh)"; then
		log_verbose "Adding zsh completions"
		config_add "$(config_profile_nonexportable_zsh)" <<-'EOF'
			command -v podman >/dev/null && podman completion -f"${fpath[1]}/_podman" zsh
		EOF
	fi

	if $QEMU; then
		log_verbose "Adding QEMU into container to run cross-platform images"
		# https://edofic.com/posts/2021-09-12-podman-m1-amd64/
		podman machine ssh <<-EOF
			sudo rpm-ostree install qemu-user-static
			sudo systemctl reboot
		EOF
	fi

	if $VERBOSE; then
		log_verbose "Try running Hello World"
		podman run --rm -it hello-world
	fi

	# https://davegallant.ca/blog/2021/10/11/replacing-docker-with-podman-on-macos-and-linux/
	# use docker compose with a podman pipe instead
	# this podman compose does not suppor --env-file
	#log_verbose "Install podman-compose"
	#pipx_install podman-compose

fi

if $MULTIPASS; then
	package_install Multipass
	# https://ubuntu.com/blog/docker-on-mac-and-windows-multipass
	multipass launch docker
	log_verbose "Run docker with Multipass with the command multipass docker"
fi

if $UTM; then
	log_verbose "Installing UTM - Virtual machines for Mac"
	# https://mac.getutm.app/
	# UTM is a full featured system emulator and virtual machine host for iOS and macOS
	cask_install utm
	log_verbose "UTM installed - launch from Applications folder"
fi

if $KRUNVM; then
	log_verbose "Installing krunvm - Create MicroVMs from OCI images"
	# https://github.com/containers/krunvm
	# krunvm is a CLI tool for creating and running MicroVMs using OCI images
	package_install krunvm
	log_verbose "krunvm installed - use 'krunvm create' to create VMs from container images"
fi
