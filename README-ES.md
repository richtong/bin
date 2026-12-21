# Infrastructure Binary Utility commands

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md) | [हिन्दी](README-HI.md)

Este repositorio contiene una colección de scripts de conveniencia para instalar
y gestionar entornos de desarrollo.

## Descripción general

Estos scripts están diseñados principalmente para macOS y Linux (Ubuntu) y
ayudan a configurar diversas herramientas, aplicaciones y configuraciones del
sistema. Son de carácter experimental y se desarrollan activamente.

## Documentación

Para obtener información detallada sobre cada script, incluidos su propósito,
uso y parámetros, consulte la guía completa:

**[>> Documentación de scripts y herramientas (PROMPT.md)](PROMPT.md)**

## Instalación

`bin/` es un **entorno de desarrollo**: se sitúa aguas abajo de `tne-plugins`,
que es el propietario de la plataforma de ejecución. Instale primero la
plataforma.

### Paso 1 — Plataforma (no requiere ninguna cadena de herramientas previa)

```bash
# Install Claude Code (pick one)
brew install --cask claude
# or: npm install -g @anthropic-ai/claude-code

# Install the TNE plugin
claude plugin install tne@tne-plugins

# Inside Claude Code — bootstrap runtime deps then AI stack:
/tne:p-cio-install0-bootstrap    # brew, bash 5, git, mise, direnv
/tne:p-cio-llm0-install          # litellm, cliproxyapi, LaunchAgent
```

### Paso 2 — Entorno de desarrollo (este repositorio)

Una vez instalado tne-plugins, `pre-install.sh` automatiza los dos pasos
anteriores y además clona el monorepositorio src. O ejecute `install.sh`
directamente si ya tiene el repositorio descargado:

```bash
bash pre-install.sh    # Homebrew + claude + plugin install + bootstrap (bare Mac)
bash install.sh        # 1Password, chezmoi dotfiles, zsh, git tools, SSH config
```

`install.sh` es **solo para desarrollo**: asume que tne-plugins ya está
instalado y que `p-cio-install0-bootstrap` ya se ha ejecutado. Añade
herramientas que la propia plataforma no necesita.

### Qué vive dónde

| Capa                  | Ubicación          | Contiene                                                                |
| --------------------- | ------------------ | ----------------------------------------------------------------------- |
| Plataforma            | `tne-plugins`      | Dependencias de ejecución, pila de IA, LaunchAgent, scripts de servicio |
| Entorno de desarrollo | `bin/` (este repo) | 1Password, chezmoi, zsh, herramientas git, scripts de instalación       |
| Bibliotecas           | `lib/`             | Bibliotecas bash/make compartidas usadas por los scripts de bin/        |

Consulte `r-cio-install90-dep-layers` en tne-plugins para ver la regla
completa que lo rige.

### Cómo encontrar un instalador específico

```bash
grep -i "docker" install-*.sh
```

## Gestión del entorno

- **Gestión de versiones:** `asdf` se usa para gestionar las versiones de las
  herramientas (Node, Python, etc.) mediante archivos `.tool-versions`.
- **Entornos por directorio:** se recomienda `direnv` para gestionar variables
  de entorno por directorio mediante archivos `.envrc`. Es ideal para cargar
  secretos desde 1Password o activar entornos virtuales de Python.

## Personalización de paquetes

Los scripts de instalación usan el operador de adición `+=` para los arreglos
de paquetes (`PACKAGE`, `PYTHON_PACKAGE`, `NODE_PACKAGE`, etc.). Esto significa
que puede inyectar paquetes adicionales definiendo el arreglo antes de ejecutar
un script:

```bash
# Install markdown tools plus an extra brew package
PACKAGE=(my-extra-tool) ./install-markdown.sh

# Add extra Python packages alongside the script defaults
PYTHON_PACKAGE=(my-py-tool) ./install-markdown.sh
```

Los paquetes propios del script se añaden a lo que usted proporcione, de modo
que tanto sus extras como los valores predeterminados del script se instalan en
una sola ejecución.

## Peculiaridades conocidas de la instalación

### uv y los avisos de privacidad TCC de macOS

`uv` se instala mediante `brew install uv` (a nivel de sistema, disponible para
todos los usuarios y LaunchAgents).

**El problema del aviso TCC:** `brew install uv` coloca el binario en una ruta
versionada de Cellar (p. ej. `/opt/homebrew/Cellar/uv/0.11.23/bin/uv`). TCC de
macOS asocia los permisos de privacidad a la **ruta exacta resuelta del
binario**. Cada `brew upgrade uv` crea un nuevo directorio de Cellar: TCC ve un
binario nuevo y sin permisos y vuelve a mostrar el aviso _"uv would like to
access data from other apps"_ al iniciar sesión desde los LaunchAgents.

**La solución — `uv-tcc-grant.sh`:** concede TCC tanto al enlace simbólico
estable del keg de Homebrew (`/opt/homebrew/bin/uv`, que nunca cambia al
actualizar) como a la ruta actual resuelta de Cellar (cubre las versiones de
macOS que resuelven los enlaces simbólicos al comprobar TCC). Un agente launchd
`WatchPath` (`ai.tne.uv-tcc-grant`) vigila `/opt/homebrew/Cellar/uv` y vuelve a
ejecutar la concesión automáticamente después de cada `brew upgrade uv`, de modo
que la nueva ruta de Cellar siempre queda cubierta.

Ejecútelo una vez después de la instalación, o cada vez que reaparezcan los
avisos:

```bash
bash bin/uv-tcc-grant.sh
```

Requiere que Terminal tenga **Acceso total al disco** en Ajustes del Sistema →
Privacidad y seguridad (necesario una vez para escribir en la base de datos
TCC).

### Autocompletado de shell de 1Password — la guarda `[[ -o interactive ]]` es obligatoria

`OMZP::1password` (el plugin de 1Password de oh-my-zsh) ejecuta
incondicionalmente `op completion zsh >| _op &|` (en segundo plano, desvinculado)
en cada carga, incluso cuando el archivo de autocompletado ya existe. Si el
demonio de 1Password está bloqueado o es lento, ese trabajo en segundo plano se
queda colgado indefinidamente en estado `SN` (inactivo, baja prioridad) y nunca
se recoge. En una sesión de desarrollo larga en la que se crean muchos shells de
inicio de sesión no interactivos (la herramienta Bash de Claude Code, hooks de
direnv, servicios de launchd), se acumulan cientos de procesos `op completion
zsh` atascados.

`install-1password.sh` escribe esta guarda en `~/.zshrc`:

```zsh
[[ -o interactive ]] && zinit snippet OMZP::1password
```

Esto garantiza que el plugin solo se cargue en shells realmente interactivos
(pestañas de iTerm, terminales de VS Code) donde el usuario ya ha desbloqueado
1Password. Los shells de inicio de sesión no interactivos (`zsh -lc`,
`bash -lc`) lo omiten por completo.

**`install-zsh.sh` no escribe este bloque**: pertenece exclusivamente a
`install-1password.sh`, de modo que la justificación y el código viven juntos.

Si se acumulan procesos atascados, elimínelos con:

```bash
pkill -f 'op completion zsh'
```

## Gestión de secretos

Se recomienda encarecidamente evitar almacenar secretos "en reposo". Use
1Password (`install-1password.sh`). El antiguo marco de Veracrypt y `stow` está
obsoleto y desactivado por defecto; se conserva solo como legado opcional. Consulte
[`install-secrets.sh`](./install-secrets.sh) y la documentación en
[`PROMPT.md`](./PROMPT.md) para obtener más detalles.

### `add-user.sh`

Añade un nuevo usuario a la máquina local, configurando su UID, grupos,
contraseña y claves SSH.

### `change-string.sh`

Una utilidad para realizar una búsqueda y reemplazo global de una cadena en uno
o más archivos.

### `change-user.sh`

Cambia el UID y el GID de un usuario para que coincidan con los valores
especificados en un archivo de usuario.

### `checkaws.py`

Un script de Python para comprobar y validar las credenciales de AWS en el
entorno.

### `claude-clean.sh`

Limpia los procesos huérfanos de Claude Code (procesos node, bash y zombi
filtrados). Sin opciones, solo elimina huérfanos y zombis. Use `-f` para forzar
la terminación de todos los procesos relacionados con Claude, `-n` para una
ejecución en seco y `-9` para SIGKILL.

### `cleanup-brew.sh`

Un script para limpiar paquetes de Homebrew en macOS.

### `compass-arena-all-models.sh`

Recorre en ida y vuelta cada modelo que `litellm` informa actualmente a través
del proxy iniciado por `compass.sh` y clasifica cada uno como pass/skip/fail,
escribiendo un resumen JSON (opciones `--base-url`, `--output`,
`--min-pass-rate`; los valores predeterminados son `http://127.0.0.1:4000`, la
salida estándar y un umbral de tasa de aprobación del 80 %). Omite los modelos
que coinciden con `arena-exclusions.yaml` (p. ej. modelos solo de imagen o de
inferencia local que no hablan el contrato chat-completions) y clasifica una
respuesta 401/429 o un cuerpo de respuesta "no credentials configured" como
omisión (skip) en lugar de fallo, de modo que la falta de una clave de un
proveedor no hunda toda la ejecución. Requiere `LITELLM_MASTER_KEY` en el
entorno: ejecútelo mediante
`op run --env-file ~/.config/tne/op-secrets.env -- compass-arena-all-models.sh`
contra un proxy iniciado por `compass.sh` que a su vez se haya iniciado bajo
`op run` (véase `compass.sh` más abajo: un proceso litellm que ya se esté
ejecutando sin secretos no se reiniciará ni se le reinyectarán secretos, y todos
los modelos detrás de él informarán "no credentials configured"). Lo usa
`tests/compass.bats` (nivel e2e-full) y también se puede usar de forma
independiente.

A fecha de 2026-10-24, sobre la lista completa de modelos configurados (81
entradas): 44 pasan, 20 se omiten (modelos locales/de imagen/omni sin
credenciales o con un contrato no compatible), 17 fallan: 72 % de aprobación,
justo por debajo del umbral predeterminado del 80 %. Los fallos restantes son
por proveedor, no sistémicos: cuatro modelos `or-*` de OpenRouter y tres modelos
`nemotron-*` devuelven 401 (clave de OpenRouter obsoleta/rotada), cuatro
entradas de OpenAI `gpt-5.4*`/`gpt-5.3-codex-spark`/`routellm` devuelven 400
(forma de la solicitud o ID de modelo no coincidente), cuatro entradas `gpt-6-*`
y `gemini-robotics-er-1.6-preview` devuelven 404 (IDs de modelo upstream
obsoletos/renombrados) y `gemini-nano-banana-2.1` devuelve 500. Ninguno apunta a
un problema de infraestructura de `compass.sh`/litellm: cada uno es un problema
individual de clave de proveedor o de deriva del catálogo de modelos que debe
seguirse por separado.

### `compass.sh`

Lanzador con backend conmutable y punto de entrada de arneses (meta-arnés) que
es propietario de `litellm` y de la infraestructura general de backends de
modelos (mlflow, postgres, redis, cliproxyapi, routellm, lms-server) para que
Claude Code y otros arneses puedan cambiar entre backends de modelos mediante un
único proxy litellm local. Las opciones son `-H harness` (qué binario CLI
ejecutar, por defecto `claude`) y `-P provider` (a qué modelo/proveedor
enrutar a través del proxy); todo lo que sigue a las opciones, o a un `--`
literal, se pasa tal cual al binario de arnés resuelto. `--status` imprime una
tabla de estado puerto por puerto y termina; `--stop` detiene los sidecars de
los que es propietario compass (postgres/redis se dejan en ejecución). Sin
opciones ni argumentos, inicia/verifica la pila y termina (modo solo servicio,
p. ej. un LaunchAgent).

Requiere que todas las claves de proveedor de su lista de validación
(`LITELLM_MASTER_KEY`, `MOONSHOT_API_KEY`, `MINIMAX_API_KEY`,
`MINIMAX_PLAN_KEY`, `Z_AI_PLAN_KEY`, `ALIBABA_PLAN_KEY`, `DEEPSEEK_API_KEY`,
`OPENROUTER_API_KEY`, `GEMINI_API_KEY`, `SAMBANOVA_API_KEY`,
`CLIPROXYAPI_KEY`, `OPENAI_API_KEY`, `LM_STUDIO_API_TOKEN`) estén definidas en
el entorno; la invocación canónica es
`op run --env-file ~/.config/tne/op-secrets.env -- compass.sh`. Solo inicia
litellm `if ! port_open "$LITELLM_PORT"`: si un proceso litellm ya está
escuchando en ese puerto (p. ej. de una invocación anterior con otro origen de
secretos), `compass.sh` lo deja en ejecución tal cual y no le reinyecta
secretos; para recoger secretos corregidos, ejecute `compass.sh --stop` y
reinicie bajo `op run`.

### `conda-activate.sh`

Un script sencillo para activar el entorno conda `restart`.

### `create-agents-authorized-keys.sh`

Agrega las claves públicas de los usuarios para conceder acceso a las cuentas de
agente.

### `create-prebuild-private.sh`

(Linux) Crea un directorio cifrado para los secretos de pre-compilación.

### `create-private-prebuild.sh`

(macOS) Crea una imagen de disco cifrada para los scripts de pre-compilación.

### `delete-google-user.sh`

Elimina un usuario de Google Workspace y archiva sus datos.

### `disk-info.sh`

Muestra información detallada sobre los dispositivos de almacenamiento
conectados.

### `disk-wipe.sh`

Borra un disco de forma segura. **Úselo con extrema precaución.**

### `docker-list-tags.sh`

Lista todas las etiquetas de una imagen de Docker en un registro público.

### `docker-machine-create.sh`

Crea un Docker Swarm en una serie de hosts.

### `dotfiles-backup.sh`

Respalda los dotfiles existentes antes de enlazarlos desde un repositorio.

### `dotfiles-to-repo.sh`

Mueve los dotfiles a un repositorio gestionado con `stow`.

### `download-acml.sh`

Descarga la AMD Core Math Library (ACML).

### `exif-copy.sh`

Copia los metadatos EXIF entre archivos de imagen.

### `find-broken-symlinks.sh`

Encuentra y lista los enlaces simbólicos rotos.

### `fix-ssh-permissions.sh`

Corrige los permisos de archivo de las claves SSH y de otros directorios
sensibles.

### `gcloud-create.sh`

Configura un proyecto de Google Cloud Platform para Terraform.

### `gcloud-serviceaccount-create.sh`

Crea una cuenta de servicio de Google Cloud.

### `get-ip.sh`

Obtiene la dirección IP de un host.

### `git-create-repo.sh`

Crea un repositorio de GitHub (privado por defecto) y activa delete_branch_on_merge, o aplica esa configuración a un repositorio existente.

### `git-ls-large.sh`

Lista los archivos grandes de un repositorio git.

### `git-merge-repos.sh`

Fusiona un repositorio git en otro.

### `git-set-default-branch.sh`

Cambia la rama predeterminada de un repositorio de GitHub.

### `git-submodule.sh`

Punto de entrada único para todos los flujos de trabajo de submódulos de git:
`git-submodule.sh <verb> [flags]`. Sin verbo ejecuta `pull`. Sustituye a la
antigua familia `git-submodule-*.sh` (18 archivos, 8 de ellos alias de enlaces
simbólicos); consulte [Migración](#migración-desde-git-submodule-sh) para ver la
correspondencia entre nombres antiguos y verbos nuevos.

#### Verbos

| Verbo     | Qué hace                                                                                                                                                   |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `pull`    | Inicializa y actualiza todos los submódulos, cambia a la rama predeterminada, hace pull (`-S`: solo cambiar, `-R`: rebase)                                 |
| `track`   | Establece la rama de `.gitmodules` de cada submódulo a su predeterminada detectada                                                                         |
| `push`    | Ciclo diario: `fix`, `track`, `pull -R`, rebase upstream + push, commit del padre                                                                          |
| `fix`     | Escanea los submódulos recursivamente en busca de problemas y los corrige automáticamente (entradas obsoletas, URL faltante, HEAD desacoplado, autodelete) |
| `reset`   | **Destructivo**: `git reset --hard` + `git clean -xfd` en el padre y los submódulos                                                                        |
| `install` | Instala el Makefile de lib, los workflows y pre-commit mediante `make` en cada submódulo                                                                   |
| `hooks`   | Estandariza los hooks de pre-commit en los submódulos de la organización (`-o` org, `-f` forzar)                                                           |
| `add`     | Configuración única: hace fork de los repositorios upstream y los añade como submódulos, luego `track` + `pull`                                            |
| `rm`      | Elimina un submódulo o cambia su origen                                                                                                                    |

`git-submodule.sh <verb> -h` muestra las opciones de cada verbo.

#### Flujo

```text
git-submodule.sh add                (one-time setup: fork + add submodules)
  +-- track                         (configure .gitmodules tracking)
  +-- pull -S                       (switch submodules to default branch)
  +-- pull                          (init + sync + pull)

git-submodule.sh push               (daily workflow: sync + push + commit parent)
  +-- fix                           (step 0: auto-fix problems)
  +-- track                         (step 1: configure tracking)
  +-- pull -R                       (step 2: init + sync + pull --rebase)
  +-- foreach: upstream rebase+push (step 3: unique to push)
  +-- parent repo: commit + push    (step 4: update submodule refs)
```

#### Opciones comunes

| Opción | Descripción                                              |
| ------ | -------------------------------------------------------- |
| `-h`   | Mostrar la ayuda                                         |
| `-d`   | Alternar el modo de depuración                           |
| `-v`   | Alternar la salida detallada                             |
| `-n`   | Ejecución en seco (imprime los comandos sin ejecutarlos) |
| `-l`   | Nombre del remoto de origen (predeterminado: `origin`)   |
| `-p`   | Ruta al repositorio (predeterminado: `$PWD`)             |

No todos los verbos aceptan todas las opciones; consulte `-h` para cada verbo.

#### Ejemplos

```bash
git-submodule.sh                   # same as: pull
git-submodule.sh pull -R -n        # dry run a rebase sync
git-submodule.sh pull -S           # just switch every submodule to its default branch
git-submodule.sh push              # recursive: fix, track, pull -R, rebase upstream, push, commit parent
git-submodule.sh push -r "bin lib" # explicit mode: listed repos only
git-submodule.sh hooks -o extern -p /path/to/repo
git-submodule.sh add -u richtong   # fork from richtong org
```

Todos los verbos usan `git_default_branch()` de `lib-git.sh` para detectar la
rama predeterminada: primero `remote/HEAD` en caché (sin red), luego
`git remote set-head -a` y por último `main`.

#### Migración desde `git-submodule-*.sh`

Los nombres antiguos, incluidos todos los alias de enlaces simbólicos, se
eliminaron sin dejar shims.

| Script antiguo                                            | Comando nuevo              |
| --------------------------------------------------------- | -------------------------- |
| `git-submodule-pull.sh`, `git-submodule-update.sh`        | `git-submodule.sh pull`    |
| `git-submodule-checkout-default.sh`, `-switch-default.sh` | `git-submodule.sh pull -S` |
| `git-submodule-track.sh`, `git-submodule-set-branch.sh`   | `git-submodule.sh track`   |
| `git-submodule-sync.sh`, `git-submodule-commit-push.sh`   | `git-submodule.sh push`    |
| `git-submodule-doctor.sh`, `-detect-and-fix.sh`           | `git-submodule.sh fix`     |
| `git-submodule-reset.sh`, `git-submodule-clean-all.sh`    | `git-submodule.sh reset`   |
| `git-submodule-bootstrap.sh`, `-install-lib.sh`           | `git-submodule.sh install` |
| `git-submodule-pre-commit.sh`                             | `git-submodule.sh hooks`   |
| `git-submodule-fork-init.sh`, `-upstream-install.sh`      | `git-submodule.sh add`     |
| `git-submodule-rm.sh`                                     | `git-submodule.sh rm`      |

### `hashdeep-audit.sh`

Audita un directorio frente a un archivo hashdeep.

### `hashdeep-create.sh`

Crea un archivo hashdeep para un conjunto de archivos o directorios.

### `install-1password.sh`

Instala 1Password y su CLI.

### `install-11template.sh`

Instala 11template.

### `install-accounts.sh`

Añade grupos y usuarios desde archivos (obsoleto).

### `install-agent.sh`

Instala la configuración para un agente desatendido.

### `install-agents.sh`

Copia los scripts de ssh y de pre-compilación para cada agente.

### `install-ai.sh`

Instala herramientas de IA de escritorio.

### `install-android-tools.sh`

Instala Android Studio y las herramientas de plataforma.

### `install-android.sh`

Instala Android Studio.

### `install-ansible.sh`

Instala Ansible.

### `install-asdf.sh`

Instala asdf para gestionar múltiples versiones de entornos de ejecución.

### `install-auth0.sh`

Instala la CLI de Auth0.

### `install-aws-config.sh`

Configura las credenciales y los ajustes de AWS.

### `install-aws-local.sh`

Instala herramientas para el desarrollo local con AWS.

### `install-bash-completion.sh`

Instala el autocompletado de bash.

### `install-bazel.sh`

Instala la herramienta de compilación Bazel.

### `install-bcm43228.sh`

Instala el controlador Wi-Fi BCM43228.

### `install-benchmark.sh`

Instala herramientas de benchmarking.

### `install-chezmoi.sh`

Instala chezmoi para la gestión de dotfiles.

### `install-choco.ps1`

(Windows) Instala el gestor de paquetes Chocolatey.

### `install-comfyui.sh`

Instala ComfyUI y sus modelos.

### `install-conda.sh`

Instala Miniconda o Anaconda.

### `install-cssh.sh`

Instala ClusterSSH.

### `install-deluge.sh`

Instala el cliente BitTorrent Deluge.

### `install-dev-repos.sh`

Instala los repositorios auxiliares de desarrollo estándar.

### `install-divvy.sh`

Instala Divvy, un gestor de ventanas para macOS.

### `install-docker-alternative.sh`

Instala alternativas a Docker como Podman, Lima y Colima.

### `install-docker-for-mac.sh`

Instala Docker para Mac.

### `install-docker.sh`

Instala Docker, Docker Machine y Docker Compose.
En macOS usa solo el cask de Homebrew `docker-desktop` (sin alternativa dmg).

### `install-dorothy.sh`

Instala Dorothy, un gestor de dotfiles.

### `install-dropbox.sh`

Instala Dropbox.

### `install-dwa182.sh`

Instala el controlador del adaptador Wi-Fi D-Link DWA-182.

### `install-ecryptfs.sh`

Instala y configura eCryptfs.

### `install-enpass.sh`

Instala el gestor de contraseñas Enpass.

### `install-flocker.sh`

Instala el gestor de volúmenes de Docker Flocker.

### `install-fonts.sh`

Instala diversas fuentes tipográficas.

### `install-gazebo.sh`

Instala Gazebo y OpenDroneMap. ### `install-gitter.sh`

Instala la herramienta de mensajería instantánea Gitter.

### `install-google-cloud-sdk.sh`

Instala el Google Cloud SDK y los componentes principales (`kubectl`,
`gke-gcloud-auth-plugin`), proporcionando gestión por CLI de los recursos de GCP
de forma similar a como la CLI de AWS gestiona AWS. Opcionalmente instala
[GAM](https://github.com/GAM-team/GAM) (Google Workspace Admin Manager) para
gestionar usuarios, grupos y unidades organizativas de Google Workspace desde la
línea de comandos.

```bash
# Install Google Cloud SDK only (default)
./install-google-cloud-sdk.sh

# Also install GAM for Google Workspace administration
./install-google-cloud-sdk.sh -g
```

### `install-google-chrome.sh`

Instala Google Chrome y Chrome Remote Desktop.

### `install-google-drive.sh`

Instala Google Drive en Mac y rclone en Linux.

### `install-gpg.sh`

Instala GPG y exporta las claves secretas.

### `install-grub.sh`

Configura GRUB para que no sea silencioso durante el arranque.

### `install-hammerspoon.sh`

Instala Hammerspoon y varios Spoons de gestión de ventanas.

### `install-hfs.sh`

Instala herramientas para montar unidades HFS+ en Linux.

### `install-hugin.sh`

Instala el ensamblador de panoramas Hugin y sus dependencias en Mac.

### `install-iam-key-daemon.sh`

Instala un demonio para sincronizar las claves IAM de AWS con una máquina Linux.

### `install-intel-opencl.sh`

Instala el paquete Intel OpenCL SRB 5.

### `install-intel-realsense.sh`

Instala el SDK de Intel RealSense en Mac.

### `install-iterm2.sh`

Instala iTerm2, perfiles dinámicos e integraciones de shell.

### `install-java.sh`

Instala el SDK de Java con soporte para jenv o asdf.

### `install-jenv.sh`

Instala jenv para gestionar entornos de Java.

### `install-jupyter.sh`

Instala JupyterLab y muchas extensiones útiles. ### `install-lint.sh`

Instala un conjunto de linters para varios lenguajes de programación.

### `install-mac-wireless.sh`

Una utilidad para gestionar redes inalámbricas en macOS.

### `install-machines.sh`

(Obsoleto) Instala y configura cuentas para máquinas de pruebas y despliegue.

### `install-menumeters.sh`

Instala MenuMeters para la monitorización del sistema en macOS.

### `install-minikube.sh`

Instala Minikube para ejecutar un clúster local de Kubernetes.

### `install-ml.sh`

Descarga varias imágenes de Docker para frameworks de aprendizaje automático.

### `install-models.sh`

Instala y gestiona modelos de IA para Ollama.

### `install-mongodb.sh`

Instala MongoDB Community Edition.

### `install-node.sh`

Instala Node.js y herramientas relacionadas.

### `install-nvidia-docker.sh`

Instala nvidia-docker para habilitar el soporte de GPU en contenedores Docker.

### `install-nvidia.sh`

Instala los controladores gráficos propietarios de NVIDIA.

### `install-nvim.sh`

Instala Neovim y sus configuraciones.

### `install-nvm.sh`

Instala Node Version Manager (nvm). ### `install-packages.sh`

Un script genérico para instalar paquetes.

### `install-pia.sh`

Instala el cliente VPN Private Internet Access.
En macOS usa solo el cask de Homebrew `private-internet-access` (sin alternativa dmg).

### `install-post-macos-upgrade.sh`

Un script que se ejecuta después de una actualización importante de macOS para
reparar Homebrew.

### `install-qgc.sh`

Instala QGroundControl.

### `install-quicktile.sh`

Instala `quicktile`, un gestor de ventanas en mosaico para XFCE.

### `install-rkt.sh`

Instala `rkt`, un entorno de ejecución de contenedores de CoreOS.

### `install-rpi-os.sh`

Escribe una imagen de Raspberry Pi OS en una tarjeta SD.

### `install-rstudio.sh`

Instala R y RStudio.

### `install-ruby.sh`

Instala Ruby.

### `install-rust.sh`

Instala el lenguaje de programación Rust.

### `install-samba.sh`

Instala y configura Samba.

### `install-scoop.ps1`

(Windows) Instala el gestor de paquetes Scoop.

### `install-shiftit.sh`

Instala ShiftIt, un gestor de ventanas para macOS.

### `install-sound.sh`

Instala SystemEQ, un ecualizador paramétrico de todo el sistema, gratuito y de código abierto (sustituye a SoundSource); añade BlackHole en macOS anteriores a 14.4.

### `install-sphinx.sh`

Instala Sphinx y sus extensiones. ### `install-ssh-keys.sh`

Instala claves SSH desde una fuente cifrada.

### `install-ssh.ps1`

(Windows) Instala y configura OpenSSH.

### `install-ssh.sh`

Instala OpenSSH y el servidor SSH.

### `install-sshfs.sh`

Instala `sshfs` para montar sistemas de archivos remotos mediante SSH.

### `install-ssmtp.sh`

Instala y configura `ssmtp` para enviar correo electrónico.

### `install-stylelint.sh`

Instala `stylelint` para analizar CSS y PostCSS.

### `install-sublime.sh`

Instala Sublime Text y los paquetes recomendados.

### `install-tailscale.sh`

Instala Tailscale, una VPN sin configuración.

### `install-tensorflow.sh`

Instala TensorFlow.

### `install-thefuck.sh`

Instala `thefuck`, una herramienta de línea de comandos que corrige errores.

### `install-tlp.sh`

Instala TLP para la gestión de energía de portátiles.

### `install-travis.sh`

Instala la herramienta de línea de comandos de Travis CI.

### `install-typescript.sh`

Instala TypeScript.

### `install-ufw.sh`

Instala y configura UFW (Uncomplicated Firewall).

### `install-vagrant.sh`

Instala Vagrant y VirtualBox.

### `install-veracrypt.sh`

Instala el software de cifrado de discos VeraCrypt. Obsoleto: use 1Password en
su lugar. Se conserva como legado opcional.

### `install-vim.py`

Un script de Python para instalar una configuración personalizada de Vim.

### `install-vpn.sh`

Instala NordVPN, NordLocker y NordPass (predeterminado). Las aplicaciones de Proton están obsoletas y solo se instalan con `-p`.

### `install-vscode.sh`

Instala Visual Studio Code y una lista de extensiones.

### `install-yubikey.sh`

Instala las aplicaciones YubiKey Manager y Authenticator.

### `install-zfs-quotas.sh`

Configura las cuotas de ZFS para usuarios y conjuntos de datos.

### `install-zotero.sh`

Instala el gestor de referencias Zotero.

### `migrate-python-pin.sh`

Lleva un repositorio al estándar exclusivo de Python 3.13
(`r-cto-dev195-tool-versions`): `.tool-versions`, `setup-python` con
`python-version-file`, sin matriz de Python, sin `lfs: true` y `python3.13` en
`.pre-commit-config.yaml`. Ejecución en seco por defecto; `-y` aplica los
cambios. Consulte [docs/migrate-python-pin.md](docs/migrate-python-pin.md).

### `remove-homebrew-ci.sh`

Quita Homebrew de los workflows de GitHub Actions de un repositorio: elimina `setup-homebrew`, reemplaza `brew install hadolint` por una descarga de versión fijada y verificada con sha256, y `brew install shellcheck` por un simple `shellcheck --version`. Ejecución en seco por defecto; `-y` aplica los cambios. Consulte [docs/remove-homebrew-ci.md](docs/remove-homebrew-ci.md).

### `bump-submodule-pointers.sh`

Mueve los punteros de submódulos desfasados de un repositorio paraguas (como `tne-ai/src`) al `origin/main` de cada submódulo. Recorre la cadena en profundidad (hoja, padre, paraguas), de modo que un cambio en `rich` también actualiza `user` y `src`. Imprime el registro de commits que actualizaría. Ejecución en seco por defecto; `-y` publica una rama `chore/bump-submodule-pointers-*` desde un worktree temporal y abre un único PR sin atribución de IA. Nunca fusiona: use `cto-dev11-merge-pr.sh`. Los PR de repositorios anidados deben fusionarse antes que el PR del paraguas. Consulte [docs/bump-submodule-pointers.md](docs/bump-submodule-pointers.md).

### `pin-tool-versions-ci.sh`

Fija shellcheck, bats y markdownlint-cli en `.tool-versions` y reemplaza sus instalaciones con apt/npm en los workflows de GitHub Actions por un único paso `jdx/mise-action` fijado por SHA, de modo que CI y los portátiles ejecuten las mismas versiones. Las herramientas mezcladas con otros paquetes se advierten y se dejan intactas; los workflows de macOS se omiten. Ejecución en seco por defecto; `-y` aplica los cambios. Se solapa con `remove-homebrew-ci.sh` en el paso "Install hadolint and shellcheck": ejecute primero ese. Consulte [docs/pin-tool-versions-ci.md](docs/pin-tool-versions-ci.md).

### `sync-model.sh`

Punto de entrada consolidado de sincronización de modelos: sustituye a los
antiguos `litellm-sync.sh`, `sync-lms.sh`, `sync-lls.sh` e
`install-lmstudio-model.sh`. En una sola pasada:

- **Sincronización en la nube:** consulta las API de proveedores en vivo
  (compatibles con OpenAI, compatibles con Anthropic, Gemini y cualquier
  proveedor de `api-keys.yaml` con `discover_all: true`), resuelve los niveles de
  modelos de cada proveedor (coincidencia de patrón → juez LLM → valor
  predeterminado versionado) y inserta o actualiza los resultados en
  `~/.config/litellm/config.yaml`.
- **Sincronización local:** registra en la misma configuración los modelos ya
  descargados de LM Studio (`lms/*`) y llama-server (`lls/*`), con una cadena de
  respaldo ordenada por tamaño y (salvo que se pase `-n`) descarga nuevos pesos
  de modelos locales usando un catálogo por niveles condicionado por
  comprobaciones de adecuación del hardware con `lms load --estimate-only`.

Lo llaman automáticamente `start-ai.sh` (con `-n`, de modo que solo actualiza
los nombres de modelos, sin descargas, en cada inicio de la pila) e
`install-ai.sh` (sin `-n`, de modo que la primera instalación también descarga
los pesos de los modelos locales). También lo usa indirectamente
`install-litellm.sh`, que lee el archivo `model-cache.env` que `sync-model.sh`
escribe en cada ejecución para que sus propios nombres de modelo de respaldo
codificados se mantengan actualizados.

Opciones principales:

- `-L` — solo local: omite la sincronización en la nube y ejecuta solo la
  sincronización de LM Studio/llama-server.
- `-n` — sin descarga: registra solo los modelos locales ya descargados (por
  defecto se descargan los pesos).
- `-l` — modo lista: imprime los modelos disponibles/configurados sin cambiar la
  configuración.
- `-f` — forzar: omite la caché de 7 días de los proveedores en la nube.
- `-0` a `-5` — incluyen niveles de modelos locales por tamaño (xsmall..mega);
  `-a` alterna la selección automática de nivel según la memoria del sistema
  (activada por defecto).

```bash
# Refresh cloud + local model names only, no local downloads (what start-ai.sh runs)
./sync-model.sh -n

# Local-only: sync/register LM Studio + llama-server models, download weights for
# whatever tiers fit this machine's memory
./sync-model.sh -L

# See what would be synced without changing litellm's config.yaml
./sync-model.sh -l
```

## Integración de Claude Code con GitHub Actions

Este repositorio está integrado con Claude Code, un asistente de IA que puede ayudar con incidencias y pull requests de GitHub. Claude puede responder a menciones, revisar código e implementar cambios directamente en su repositorio.

### Cómo usar Claude Actions

#### 1. Menciones a @claude

Puede mencionar a `@claude` en:

- Comentarios de incidencias
- Comentarios de pull requests
- El cuerpo de la incidencia al crear una nueva
- Comentarios de revisión de pull requests

Ejemplo:

```text
@claude Can you help me fix the installation script for Docker?
```

#### 2. Revisiones automáticas de pull requests

Claude revisa automáticamente los pull requests cuando se abren o se actualizan. La revisión se centra en:

- Calidad del código y buenas prácticas
- Posibles errores o problemas de seguridad
- Sugerencias de mejora
- Coherencia con el código existente

#### 3. Triaje automático de incidencias

Cuando se crean nuevas incidencias, Claude puede ayudar a clasificarlas mediante:

- El análisis de la descripción de la incidencia
- La sugerencia de etiquetas o prioridades
- La aportación de respuestas o aclaraciones iniciales
- La identificación de incidencias o documentación relacionadas

#### 4. Activadores de revisión de seguridad

Claude proporciona revisiones de seguridad reforzadas para:

- Scripts de shell (archivos `.sh`)
- Archivos que contienen secretos o credenciales
- Archivos `.env` y configuraciones de entorno
- Cualquier archivo con posibles implicaciones de seguridad

#### 5. Asignar claude-code[bot] a incidencias

Puede asignar al usuario `claude-code[bot]` a incidencias para que Claude trabaje en ellas. Esto es útil para:

- Corrección de errores
- Actualizaciones de documentación
- Refactorización de código
- Implementación de funcionalidades

Para asignar a Claude a una incidencia:

1. Abra la incidencia
2. Haga clic en "Assignees" en la barra lateral
3. Busque y seleccione "claude-code[bot]"

### Tabla de referencia rápida

| Activador                  | Acción                          | Ejemplo                                    |
| -------------------------- | ------------------------------- | ------------------------------------------ |
| `@claude` en incidencia/PR | Claude responde a la mención    | `@claude Can you explain this function?`   |
| Nuevo PR abierto           | Revisión de código automática   | Claude revisa los cambios automáticamente  |
| Nueva incidencia creada    | Triaje automático               | Claude analiza y puede sugerir etiquetas   |
| Script de shell modificado | Revisión de seguridad           | Revisión reforzada para archivos `.sh`     |
| Archivo `.env` modificado  | Alerta de seguridad             | Claude comprueba si hay secretos expuestos |
| Asignar claude-code[bot]   | Claude trabaja en la incidencia | Asignar el bot para implementar cambios    |

### Configuración del workflow

Claude Actions se configura mediante workflows de GitHub Actions en `.github/workflows/`:

- `claude.yml` - Workflow principal para las menciones a @claude y las asignaciones

Estos workflows usan la acción oficial `anthropics/claude-code-action` y requieren que se configure un secreto `ANTHROPIC_API_KEY` en los ajustes de su repositorio.

## Los servicios se inician solo mediante `compass.sh`

Ningún servicio de tne se registra con launchd ni con `brew services` al iniciar
sesión. `compass.sh` exporta `TNE_SERVICES=1` e inicia mlflow, litellm, postgres,
redis y compañía bajo demanda (`brew services run`, que no habilita el inicio
automático al iniciar sesión). Los hooks SessionStart de tne-plugins solo
inician servicios cuando `TNE_SERVICES=1` está definido.
