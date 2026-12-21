# इंफ्रास्ट्रक्चर बाइनरी यूटिलिटी कमांड

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md) | [हिन्दी](README-HI.md)

इस रिपॉज़िटरी में डेवलपमेंट एनवायरनमेंट को इंस्टॉल और प्रबंधित करने वाली सुविधाजनक
स्क्रिप्ट्स का संग्रह है।

## अवलोकन

ये स्क्रिप्ट्स मुख्य रूप से macOS और Linux (Ubuntu) के लिए बनाई गई हैं और विभिन्न
टूल्स, एप्लिकेशन और सिस्टम कॉन्फ़िगरेशन सेट करने में मदद करती हैं। ये प्रयोगात्मक
हैं और इन पर सक्रिय रूप से काम चल रहा है।

## दस्तावेज़ीकरण

प्रत्येक स्क्रिप्ट की विस्तृत जानकारी, जिसमें उसका उद्देश्य, उपयोग और पैरामीटर
शामिल हैं, के लिए कृपया व्यापक गाइड देखें:

**[>> स्क्रिप्ट और टूल दस्तावेज़ीकरण (PROMPT.md)](PROMPT.md)**

## इंस्टॉलेशन

`bin/` एक **डेवलपर एनवायरनमेंट** है — यह `tne-plugins` के बाद की परत है, जो रनटाइम
प्लेटफ़ॉर्म का स्वामी है। पहले प्लेटफ़ॉर्म इंस्टॉल करें।

### चरण 1 — प्लेटफ़ॉर्म (किसी पूर्व टूलचेन की आवश्यकता नहीं)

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

### चरण 2 — डेवलपर एनवायरनमेंट (यह रिपॉज़िटरी)

tne-plugins इंस्टॉल होने के बाद, `pre-install.sh` ऊपर के दोनों चरण स्वचालित करता है और
साथ ही src मोनोरेपो को क्लोन करता है। या यदि आपके पास पहले से चेकआउट है तो सीधे `install.sh` चलाएँ:

```bash
bash pre-install.sh    # Homebrew + claude + plugin install + bootstrap (bare Mac)
bash install.sh        # 1Password, chezmoi dotfiles, zsh, git tools, SSH config
```

`install.sh` **केवल डेवलपमेंट के लिए** है — यह मानता है कि tne-plugins पहले से इंस्टॉल है और
`p-cio-install0-bootstrap` चल चुका है। यह ऐसे टूल जोड़ता है जिनकी प्लेटफ़ॉर्म को स्वयं आवश्यकता नहीं होती।

### क्या कहाँ रहता है

| परत                | स्थान                  | विषय-वस्तु                                                          |
| ------------------ | ---------------------- | ------------------------------------------------------------------- |
| प्लेटफ़ॉर्म        | `tne-plugins`          | रनटाइम डिपेंडेंसी, AI स्टैक, LaunchAgent, सर्विस स्क्रिप्ट          |
| डेवलपर एनवायरनमेंट | `bin/` (यह रिपॉज़िटरी) | 1Password, chezmoi, zsh, git टूल, इंस्टॉल स्क्रिप्ट्स               |
| लाइब्रेरी          | `lib/`                 | bin/ स्क्रिप्ट्स द्वारा उपयोग की जाने वाली साझा bash/make लाइब्रेरी |

पूर्ण नियामक नियम के लिए tne-plugins में `r-cio-install90-dep-layers` देखें।

### किसी विशिष्ट इंस्टॉलर को खोजना

```bash
grep -i "docker" install-*.sh
```

## एनवायरनमेंट प्रबंधन

- **वर्ज़न प्रबंधन:** `.tool-versions` फ़ाइलों के माध्यम से टूल वर्ज़न (Node, Python,
  आदि) प्रबंधित करने के लिए `asdf` का उपयोग किया जाता है।
- **डायरेक्टरी-स्तरीय एनवायरनमेंट:** `.envrc` फ़ाइलों का उपयोग करके प्रति-डायरेक्टरी
  एनवायरनमेंट वेरिएबल प्रबंधित करने के लिए `direnv` की अनुशंसा की जाती है। यह 1Password से
  सीक्रेट लोड करने या Python वर्चुअल एनवायरनमेंट सक्रिय करने के लिए आदर्श है।

## पैकेज कस्टमाइज़ेशन

इंस्टॉल स्क्रिप्ट्स पैकेज ऐरे (`PACKAGE`, `PYTHON_PACKAGE`, `NODE_PACKAGE`, आदि) के लिए
`+=` एपेंड ऑपरेटर का उपयोग करती हैं। इसका अर्थ है कि स्क्रिप्ट चलाने से पहले ऐरे सेट करके
आप अतिरिक्त पैकेज जोड़ सकते हैं:

```bash
# Install markdown tools plus an extra brew package
PACKAGE=(my-extra-tool) ./install-markdown.sh

# Add extra Python packages alongside the script defaults
PYTHON_PACKAGE=(my-py-tool) ./install-markdown.sh
```

स्क्रिप्ट के अपने पैकेज आपके दिए गए पैकेजों में जोड़ दिए जाते हैं, इसलिए आपके अतिरिक्त
पैकेज और स्क्रिप्ट के डिफ़ॉल्ट दोनों एक ही रन में इंस्टॉल हो जाते हैं।

## ज्ञात इंस्टॉलेशन समस्याएँ

### uv और macOS TCC गोपनीयता प्रॉम्प्ट

`uv` को `brew install uv` के माध्यम से इंस्टॉल किया जाता है (सिस्टम-वाइड, सभी उपयोगकर्ताओं और LaunchAgents के लिए उपलब्ध)।

**TCC प्रॉम्प्ट की समस्या:** `brew install uv` बाइनरी को वर्ज़न वाले Cellar पथ पर रखता है
(जैसे `/opt/homebrew/Cellar/uv/0.11.23/bin/uv`)। macOS TCC गोपनीयता अनुमतियों को
**सटीक रेज़ॉल्व किए गए बाइनरी पथ** से जोड़ता है। हर `brew upgrade uv` एक नई Cellar डायरेक्टरी बनाता है —
TCC इसे नई, बिना अनुमति वाली बाइनरी मानता है और LaunchAgents से लॉगिन के समय फिर से
_"uv would like to access data from other apps"_ प्रॉम्प्ट दिखाता है।

**समाधान — `uv-tcc-grant.sh`:** यह स्थिर Homebrew keg सिमलिंक
(`/opt/homebrew/bin/uv`, जो अपग्रेड पर कभी नहीं बदलता) और वर्तमान रेज़ॉल्व किए गए Cellar
पथ (उन macOS वर्ज़नों के लिए जो TCC जाँचते समय सिमलिंक रेज़ॉल्व करते हैं), दोनों को TCC अनुमति देता है। एक `WatchPath` launchd
एजेंट (`ai.tne.uv-tcc-grant`) `/opt/homebrew/Cellar/uv` पर नज़र रखता है और हर `brew upgrade uv` के बाद
अनुमति देने की प्रक्रिया अपने-आप फिर चलाता है, ताकि नया Cellar पथ हमेशा कवर रहे।

इंस्टॉलेशन के बाद एक बार चलाएँ, या जब भी प्रॉम्प्ट फिर दिखाई दें:

```bash
bash bin/uv-tcc-grant.sh
```

इसके लिए System Settings → Privacy & Security में Terminal को **Full Disk Access** मिला होना
आवश्यक है (TCC डेटाबेस में लिखने के लिए एक बार चाहिए)।

### 1Password शेल कंप्लीशन — `[[ -o interactive ]]` गार्ड आवश्यक है

`OMZP::1password` (oh-my-zsh का 1Password प्लगइन) हर लोड पर बिना किसी शर्त के
`op completion zsh >| _op &|` (बैकग्राउंड में, disowned) चलाता है — तब भी जब
कंप्लीशन फ़ाइल पहले से मौजूद हो। यदि 1Password डेमन लॉक हो या धीमा हो, तो
वह बैकग्राउंड जॉब `SN` (स्लीपिंग, कम प्राथमिकता) अवस्था में अनिश्चित काल तक अटका रहता है
और कभी साफ़ नहीं होता। लंबे डेव सेशन में, जहाँ कई नॉन-इंटरैक्टिव लॉगिन
शेल बनाए जाते हैं (Claude Code Bash टूल, direnv हुक, launchd सर्विसेज़), सैकड़ों
अटकी हुई `op completion zsh` प्रोसेस जमा हो जाती हैं।

`install-1password.sh` `~/.zshrc` में यह गार्ड लिखता है:

```zsh
[[ -o interactive ]] && zinit snippet OMZP::1password
```

इससे यह सुनिश्चित होता है कि प्लगइन केवल वास्तविक इंटरैक्टिव शेल (iTerm टैब, VS Code
टर्मिनल) में लोड हो, जहाँ उपयोगकर्ता ने पहले ही 1Password अनलॉक कर रखा है। नॉन-इंटरैक्टिव लॉगिन
शेल (`zsh -lc`, `bash -lc`) इसे पूरी तरह छोड़ देते हैं।

**`install-zsh.sh` यह ब्लॉक नहीं लिखता** — यह केवल `install-1password.sh` के अधीन है, ताकि
इसका औचित्य और कोड एक साथ रहें।

यदि अटकी हुई प्रोसेस जमा हो जाएँ, तो उन्हें इस तरह समाप्त करें:

```bash
pkill -f 'op completion zsh'
```

## सीक्रेट प्रबंधन

सीक्रेट को "at rest" (निष्क्रिय अवस्था में) संग्रहीत करने से बचने की पुरज़ोर अनुशंसा की जाती है। 1Password
(`install-1password.sh`) का उपयोग करें। पुराना Veracrypt और `stow` फ़्रेमवर्क
अप्रचलित (deprecated) है और डिफ़ॉल्ट रूप से बंद है; इसे केवल opt-in लेगेसी के रूप में रखा गया है। अधिक जानकारी के लिए [`install-secrets.sh`](./install-secrets.sh) और
[`PROMPT.md`](./PROMPT.md) में दिया गया
दस्तावेज़ीकरण देखें।

### `add-user.sh`

स्थानीय मशीन में एक नया उपयोगकर्ता जोड़ता है, और उसका UID, ग्रुप, पासवर्ड
तथा SSH कुंजियाँ कॉन्फ़िगर करता है।

### `change-string.sh`

एक या अधिक फ़ाइलों में किसी स्ट्रिंग को ग्लोबल रूप से खोजकर बदलने की उपयोगिता।

### `change-user.sh`

किसी उपयोगकर्ता का UID और GID, उपयोगकर्ता फ़ाइल में निर्दिष्ट मानों के अनुरूप बदलता है।

### `checkaws.py`

एनवायरनमेंट में AWS क्रेडेंशियल की जाँच और सत्यापन करने वाली Python स्क्रिप्ट।

### `claude-clean.sh`

अनाथ (orphaned) Claude Code प्रोसेस (लीक हुई node, bash और ज़ॉम्बी
प्रोसेस) साफ़ करता है। बिना फ़्लैग के यह केवल अनाथ और ज़ॉम्बी प्रोसेस समाप्त करता है। सभी Claude-संबंधित प्रोसेस को ज़बरदस्ती
समाप्त करने के लिए `-f`, ड्राई रन के लिए `-n`, और SIGKILL के लिए `-9` का उपयोग करें।

### `cleanup-brew.sh`

macOS पर Homebrew पैकेज साफ़ करने की स्क्रिप्ट।

### `compass-arena-all-models.sh`

`compass.sh` द्वारा शुरू किए गए प्रॉक्सी के माध्यम से `litellm` द्वारा वर्तमान में बताए गए हर मॉडल का राउंड-ट्रिप परीक्षण करती है और
प्रत्येक को pass/skip/fail में वर्गीकृत करती है, तथा JSON सारांश लिखती है
(`--base-url`, `--output`, `--min-pass-rate` फ़्लैग; डिफ़ॉल्ट
`http://127.0.0.1:4000`, stdout, और 80% पास-रेट सीमा हैं)। यह `arena-exclusions.yaml` से मेल खाने वाले
मॉडल (जैसे केवल-इमेज या लोकल-इन्फ़रेंस
मॉडल जो chat-completions अनुबंध नहीं समझते) को छोड़ देती है, और 401/429
या "no credentials configured" वाले रिस्पॉन्स बॉडी को fail की बजाय skip मानती है, ताकि
एक प्रोवाइडर की कुंजी न होने से पूरा रन विफल न हो। इसके लिए एनवायरनमेंट में
`LITELLM_MASTER_KEY` आवश्यक है — चलाने का तरीका
`op run --env-file ~/.config/tne/op-secrets.env -- compass-arena-all-models.sh`
है, ऐसे `compass.sh`-द्वारा-शुरू किए गए प्रॉक्सी के विरुद्ध जो स्वयं `op run` के अंतर्गत शुरू किया गया था (नीचे
`compass.sh` देखें — बिना सीक्रेट के पहले से चल रही litellm प्रोसेस
को न पुनः शुरू किया जाएगा और न उसमें सीक्रेट डाले जाएँगे, और उसके पीछे का हर मॉडल "no credentials
configured" बताएगा)। इसका उपयोग `tests/compass.bats` (e2e-full टियर) में और स्वतंत्र रूप से होता है।

2026-10-24 तक, पूरी कॉन्फ़िगर की गई मॉडल सूची (81 प्रविष्टियाँ) के विरुद्ध: 44 pass,
20 skip (लोकल/इमेज/omni मॉडल जिनके पास क्रेडेंशियल नहीं या असमर्थित
अनुबंध है), 17 fail — 72% पास रेट, 80% डिफ़ॉल्ट सीमा से थोड़ा कम।
शेष विफलताएँ प्रोवाइडर-विशिष्ट हैं, प्रणालीगत नहीं: चार OpenRouter `or-*`
मॉडल और तीन `nemotron-*` मॉडल 401 लौटाते हैं (पुरानी/रोटेट की गई OpenRouter कुंजी),
चार OpenAI `gpt-5.4*`/`gpt-5.3-codex-spark`/`routellm` प्रविष्टियाँ 400 लौटाती हैं
(रिक्वेस्ट-शेप या मॉडल-ID बेमेल), चार `gpt-6-*` प्रविष्टियाँ और
`gemini-robotics-er-1.6-preview` 404 लौटाते हैं (अप्रचलित/नाम बदले गए अपस्ट्रीम मॉडल
ID), और `gemini-nano-banana-2.1` 500 लौटाता है। इनमें से कोई भी
`compass.sh`/litellm इन्फ्रास्ट्रक्चर की समस्या की ओर संकेत नहीं करता — हर एक अलग से
प्रोवाइडर-कुंजी या मॉडल-कैटलॉग के विचलन की समस्या है जिसे अलग से ट्रैक करना है।

### `compass.sh`

स्विच करने योग्य-बैकएंड लॉन्चर और हार्नेस एंट्रीपॉइंट (मेटा-हार्नेस) जो
`litellm` और सामान्य मॉडल-बैकएंड इन्फ्रा (mlflow, postgres, redis,
cliproxyapi, routellm, lms-server) का स्वामी है, ताकि Claude Code और अन्य हार्नेस एक ही
लोकल litellm प्रॉक्सी के माध्यम से मॉडल बैकएंड के बीच स्विच कर सकें। फ़्लैग हैं
`-H harness` (कौन-सी CLI बाइनरी चलानी है, डिफ़ॉल्ट `claude`) और `-P provider`
(प्रॉक्सी के माध्यम से किस मॉडल/प्रोवाइडर पर रूट करना है); फ़्लैग के बाद की हर चीज़,
या शाब्दिक `--` के बाद की हर चीज़, रेज़ॉल्व की गई हार्नेस बाइनरी को ज्यों-का-त्यों दी जाती है।
`--status` पोर्ट-दर-पोर्ट हेल्थ टेबल दिखाकर बाहर निकल जाता है; `--stop` compass के स्वामित्व वाले
साइडकार समाप्त करता है (postgres/redis चलते रहते हैं)।
बिना फ़्लैग/आर्ग्युमेंट के, यह स्टैक शुरू/सत्यापित करता है और बाहर निकल जाता है (केवल-सर्विस मोड,
जैसे LaunchAgent)।

इसकी सत्यापन सूची की हर प्रोवाइडर कुंजी
(`LITELLM_MASTER_KEY`, `MOONSHOT_API_KEY`, `MINIMAX_API_KEY`,
`MINIMAX_PLAN_KEY`, `Z_AI_PLAN_KEY`, `ALIBABA_PLAN_KEY`, `DEEPSEEK_API_KEY`,
`OPENROUTER_API_KEY`, `GEMINI_API_KEY`, `SAMBANOVA_API_KEY`,
`CLIPROXYAPI_KEY`, `OPENAI_API_KEY`, `LM_STUDIO_API_TOKEN`) का एनवायरनमेंट में
सेट होना आवश्यक है — मानक चलाने का तरीका
`op run --env-file ~/.config/tne/op-secrets.env -- compass.sh` है। यह litellm केवल
`if ! port_open "$LITELLM_PORT"` होने पर शुरू करता है — यदि उस पोर्ट पर पहले से कोई litellm प्रोसेस
सुन रही है (जैसे किसी पिछले, भिन्न तरीके से शुरू किए गए इनवोकेशन से)
तो `compass.sh` उसे जैसा है वैसा चलता छोड़ देता है और उसमें सीक्रेट दोबारा नहीं डालता;
सुधारे गए सीक्रेट लागू करने के लिए `compass.sh --stop` चलाएँ, फिर `op run` के अंतर्गत पुनः शुरू करें।

### `conda-activate.sh`

`restart` conda एनवायरनमेंट सक्रिय करने की एक सरल स्क्रिप्ट।

### `create-agents-authorized-keys.sh`

एजेंट खातों तक पहुँच देने के लिए उपयोगकर्ताओं की सार्वजनिक कुंजियाँ एकत्र करती है।

### `create-prebuild-private.sh`

(Linux) प्री-बिल्ड सीक्रेट के लिए एन्क्रिप्टेड डायरेक्टरी बनाती है।

### `create-private-prebuild.sh`

(macOS) प्री-बिल्ड स्क्रिप्ट्स के लिए एन्क्रिप्टेड डिस्क इमेज बनाती है।

### `delete-google-user.sh`

Google Workspace उपयोगकर्ता को हटाती है और उसका डेटा संग्रहीत (archive) करती है।

### `disk-info.sh`

जुड़े हुए स्टोरेज डिवाइसों की विस्तृत जानकारी दिखाती है।

### `disk-wipe.sh`

डिस्क को सुरक्षित रूप से मिटाती है। **अत्यधिक सावधानी से उपयोग करें।**

### `docker-list-tags.sh`

सार्वजनिक रजिस्ट्री पर किसी Docker इमेज के सभी टैग सूचीबद्ध करती है।

### `docker-machine-create.sh`

होस्ट की एक श्रृंखला पर Docker Swarm बनाती है।

### `dotfiles-backup.sh`

रिपॉज़िटरी से लिंक करने से पहले मौजूदा dotfiles का बैकअप लेती है।

### `dotfiles-to-repo.sh`

dotfiles को `stow`-प्रबंधित रिपॉज़िटरी में ले जाती है।

### `download-acml.sh`

AMD Core Math Library (ACML) डाउनलोड करती है।

### `exif-copy.sh`

इमेज फ़ाइलों के बीच EXIF मेटाडेटा कॉपी करती है।

### `find-broken-symlinks.sh`

टूटे हुए सिम्बॉलिक लिंक खोजकर सूचीबद्ध करती है।

### `fix-ssh-permissions.sh`

SSH कुंजियों और अन्य संवेदनशील डायरेक्टरियों की फ़ाइल अनुमतियाँ ठीक करती है।

### `gcloud-create.sh`

Terraform के लिए Google Cloud Platform प्रोजेक्ट सेट अप करती है।

### `gcloud-serviceaccount-create.sh`

Google Cloud सर्विस अकाउंट बनाती है।

### `get-ip.sh`

किसी होस्ट का IP पता प्राप्त करती है।

### `git-create-repo.sh`

GitHub रिपॉज़िटरी बनाती है (डिफ़ॉल्ट रूप से निजी) और delete_branch_on_merge चालू करती है, या यह सेटिंग किसी मौजूदा रिपॉज़िटरी पर लागू करती है।

### `git-ls-large.sh`

git रिपॉज़िटरी में बड़ी फ़ाइलें सूचीबद्ध करती है।

### `git-merge-repos.sh`

एक git रिपॉज़िटरी को दूसरी में मर्ज करती है।

### `git-set-default-branch.sh`

GitHub रिपॉज़िटरी की डिफ़ॉल्ट ब्रांच बदलती है।

### `git-submodule.sh`

सभी git सबमॉड्यूल वर्कफ़्लो के लिए एकल एंट्री पॉइंट: `git-submodule.sh <verb>
[flags]`। बिना verb के यह `pull` चलाता है। यह पूर्व के
`git-submodule-*.sh` परिवार (18 फ़ाइलें, जिनमें 8 सिमलिंक उपनाम थे) की जगह लेता है; पुराने नाम → नए verb के मानचित्रण के लिए
[माइग्रेशन](#git-submodule-sh-से-माइग्रेशन) देखें।

#### Verbs

| Verb      | यह क्या करता है                                                                                                                       |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `pull`    | सभी सबमॉड्यूल को Init + अपडेट करता है, डिफ़ॉल्ट ब्रांच पर स्विच करता है, pull करता है (`-S`: केवल स्विच, `-R`: rebase)                |
| `track`   | हर सबमॉड्यूल की `.gitmodules` ब्रांच को उसकी पहचानी गई डिफ़ॉल्ट पर सेट करता है                                                        |
| `push`    | दैनिक चक्र: `fix`, `track`, `pull -R`, अपस्ट्रीम rebase + push, पैरेंट कमिट                                                           |
| `fix`     | सबमॉड्यूल में समस्याओं के लिए पुनरावर्ती स्कैन करता है और स्वतः ठीक करता है (पुरानी प्रविष्टियाँ, गुम URL, detached HEAD, autodelete) |
| `reset`   | **विनाशकारी**: पैरेंट और सबमॉड्यूल पर `git reset --hard` + `git clean -xfd`                                                           |
| `install` | हर सबमॉड्यूल में `make` के माध्यम से lib Makefile, workflows और pre-commit इंस्टॉल करता है                                            |
| `hooks`   | संगठन-स्वामित्व वाले सबमॉड्यूल में pre-commit हुक मानकीकृत करता है (`-o` org, `-f` force)                                             |
| `add`     | एक-बारीय सेटअप: अपस्ट्रीम रिपॉज़िटरी फ़ॉर्क करता है और सबमॉड्यूल के रूप में जोड़ता है, फिर `track` + `pull`                           |
| `rm`      | सबमॉड्यूल हटाता है या उसका origin बदलता है                                                                                            |

`git-submodule.sh <verb> -h` प्रत्येक verb के फ़्लैग दिखाता है।

#### पाइपलाइन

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

#### सामान्य फ़्लैग

| फ़्लैग | विवरण                                    |
| ------ | ---------------------------------------- |
| `-h`   | सहायता दिखाएँ                            |
| `-d`   | डिबग मोड टॉगल करें                       |
| `-v`   | वर्बोज़ आउटपुट टॉगल करें                 |
| `-n`   | ड्राई रन (कमांड बिना चलाए प्रिंट करें)   |
| `-l`   | Origin रिमोट का नाम (डिफ़ॉल्ट: `origin`) |
| `-p`   | रिपॉज़िटरी का पथ (डिफ़ॉल्ट: `$PWD`)      |

हर verb हर फ़्लैग स्वीकार नहीं करता; verb के लिए `-h` देखें।

#### उदाहरण

```bash
git-submodule.sh                   # same as: pull
git-submodule.sh pull -R -n        # dry run a rebase sync
git-submodule.sh pull -S           # just switch every submodule to its default branch
git-submodule.sh push              # recursive: fix, track, pull -R, rebase upstream, push, commit parent
git-submodule.sh push -r "bin lib" # explicit mode: listed repos only
git-submodule.sh hooks -o extern -p /path/to/repo
git-submodule.sh add -u richtong   # fork from richtong org
```

सभी verb डिफ़ॉल्ट ब्रांच पहचानने के लिए `lib-git.sh` का `git_default_branch()` उपयोग करते हैं:
पहले कैश किया हुआ `remote/HEAD` (बिना नेटवर्क), फिर `git remote set-head -a`,
और फिर `main`।

#### `git-submodule-*.sh` से माइग्रेशन

सभी सिमलिंक उपनामों सहित पुराने नाम बिना किसी शिम के हटा दिए गए हैं।

| पुरानी स्क्रिप्ट                                          | नया कमांड                  |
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

किसी डायरेक्टरी का hashdeep फ़ाइल के विरुद्ध ऑडिट करती है।

### `hashdeep-create.sh`

फ़ाइलों या डायरेक्टरियों के समूह के लिए hashdeep फ़ाइल बनाती है।

### `install-1password.sh`

1Password और उसका CLI इंस्टॉल करती है।

### `install-11template.sh`

11template इंस्टॉल करती है।

### `install-accounts.sh`

फ़ाइलों से ग्रुप और उपयोगकर्ता जोड़ती है (अप्रचलित)।

### `install-agent.sh`

अनअटेंडेड एजेंट के लिए कॉन्फ़िगरेशन इंस्टॉल करती है।

### `install-agents.sh`

प्रत्येक एजेंट के लिए ssh और prebuild स्क्रिप्ट कॉपी करती है।

### `install-ai.sh`

डेस्कटॉप AI टूल इंस्टॉल करती है।

### `install-android-tools.sh`

Android Studio और प्लेटफ़ॉर्म टूल इंस्टॉल करती है।

### `install-android.sh`

Android Studio इंस्टॉल करती है।

### `install-ansible.sh`

Ansible इंस्टॉल करती है।

### `install-asdf.sh`

कई रनटाइम वर्ज़न प्रबंधित करने के लिए asdf इंस्टॉल करती है।

### `install-auth0.sh`

Auth0 CLI इंस्टॉल करती है।

### `install-aws-config.sh`

AWS क्रेडेंशियल और सेटिंग्स कॉन्फ़िगर करती है।

### `install-aws-local.sh`

लोकल AWS डेवलपमेंट के लिए टूल इंस्टॉल करती है।

### `install-bash-completion.sh`

bash कंप्लीशन इंस्टॉल करती है।

### `install-bazel.sh`

Bazel बिल्ड टूल इंस्टॉल करती है।

### `install-bcm43228.sh`

BCM43228 Wi-Fi ड्राइवर इंस्टॉल करती है।

### `install-benchmark.sh`

बेंचमार्किंग टूल इंस्टॉल करती है।

### `install-chezmoi.sh`

dotfile प्रबंधन के लिए chezmoi इंस्टॉल करती है।

### `install-choco.ps1`

(Windows) Chocolatey पैकेज मैनेजर इंस्टॉल करती है।

### `install-comfyui.sh`

ComfyUI और उसके मॉडल इंस्टॉल करती है।

### `install-conda.sh`

Miniconda या Anaconda इंस्टॉल करती है।

### `install-cssh.sh`

ClusterSSH इंस्टॉल करती है।

### `install-deluge.sh`

Deluge BitTorrent क्लाइंट इंस्टॉल करती है।

### `install-dev-repos.sh`

मानक सहायक डेवलपमेंट रिपॉज़िटरी इंस्टॉल करती है।

### `install-divvy.sh`

macOS के लिए विंडो मैनेजर Divvy इंस्टॉल करती है।

### `install-docker-alternative.sh`

Podman, Lima और Colima जैसे Docker विकल्प इंस्टॉल करती है।

### `install-docker-for-mac.sh`

Docker for Mac इंस्टॉल करती है।

### `install-docker.sh`

Docker, Docker Machine और Docker Compose इंस्टॉल करती है।
macOS पर केवल Homebrew cask `docker-desktop` का उपयोग होता है (dmg विकल्प नहीं)।

### `install-dorothy.sh`

dotfile मैनेजर Dorothy इंस्टॉल करती है।

### `install-dropbox.sh`

Dropbox इंस्टॉल करती है।

### `install-dwa182.sh`

D-Link DWA-182 Wi-Fi एडाप्टर ड्राइवर इंस्टॉल करती है।

### `install-ecryptfs.sh`

eCryptfs इंस्टॉल और सेट अप करती है।

### `install-enpass.sh`

Enpass पासवर्ड मैनेजर इंस्टॉल करती है।

### `install-flocker.sh`

Flocker Docker वॉल्यूम मैनेजर इंस्टॉल करती है।

### `install-fonts.sh`

विभिन्न फ़ॉन्ट इंस्टॉल करती है।

### `install-gazebo.sh`

Gazebo और OpenDroneMap इंस्टॉल करती है। ### `install-gitter.sh`

Gitter इंस्टेंट मैसेजिंग टूल इंस्टॉल करती है।

### `install-google-cloud-sdk.sh`

Google Cloud SDK और मुख्य घटक (`kubectl`,
`gke-gcloud-auth-plugin`) इंस्टॉल करती है, जिससे GCP संसाधनों का CLI प्रबंधन उसी तरह संभव होता है जैसे
AWS CLI AWS का प्रबंधन करता है। वैकल्पिक रूप से
[GAM](https://github.com/GAM-team/GAM) (Google Workspace Admin Manager) इंस्टॉल करती है, जिससे
कमांड लाइन से Google Workspace के उपयोगकर्ता, ग्रुप और संगठनात्मक इकाइयाँ प्रबंधित की जा सकती हैं।

```bash
# Install Google Cloud SDK only (default)
./install-google-cloud-sdk.sh

# Also install GAM for Google Workspace administration
./install-google-cloud-sdk.sh -g
```

### `install-google-chrome.sh`

Google Chrome और Chrome Remote Desktop इंस्टॉल करती है।

### `install-google-drive.sh`

Mac पर Google Drive और Linux पर rclone इंस्टॉल करती है।

### `install-gpg.sh`

GPG इंस्टॉल करती है और सीक्रेट कुंजियाँ एक्सपोर्ट करती है।

### `install-grub.sh`

GRUB को बूट के दौरान मौन न रहने के लिए कॉन्फ़िगर करती है।

### `install-hammerspoon.sh`

Hammerspoon और विभिन्न विंडो प्रबंधन Spoons इंस्टॉल करती है।

### `install-hfs.sh`

Linux पर HFS+ ड्राइव माउंट करने के टूल इंस्टॉल करती है।

### `install-hugin.sh`

Mac पर Hugin पैनोरमा स्टिचर और उसकी डिपेंडेंसी इंस्टॉल करती है।

### `install-iam-key-daemon.sh`

AWS IAM कुंजियों को Linux मशीन से सिंक करने वाला डेमन इंस्टॉल करती है।

### `install-intel-opencl.sh`

Intel OpenCL SRB 5 पैकेज इंस्टॉल करती है।

### `install-intel-realsense.sh`

Mac पर Intel RealSense SDK इंस्टॉल करती है।

### `install-iterm2.sh`

iTerm2, डायनामिक प्रोफ़ाइल और शेल इंटीग्रेशन इंस्टॉल करती है।

### `install-java.sh`

jenv या asdf के समर्थन के साथ Java SDK इंस्टॉल करती है।

### `install-jenv.sh`

Java एनवायरनमेंट प्रबंधित करने के लिए jenv इंस्टॉल करती है।

### `install-jupyter.sh`

JupyterLab और कई उपयोगी एक्सटेंशन इंस्टॉल करती है। ### `install-lint.sh`

विभिन्न प्रोग्रामिंग भाषाओं के लिए लिंटर का समूह इंस्टॉल करती है।

### `install-mac-wireless.sh`

macOS पर वायरलेस नेटवर्क प्रबंधित करने की उपयोगिता।

### `install-machines.sh`

(अप्रचलित) परीक्षण और डिप्लॉयमेंट मशीनों के लिए खाते इंस्टॉल और कॉन्फ़िगर करती है।

### `install-menumeters.sh`

macOS पर सिस्टम मॉनिटरिंग के लिए MenuMeters इंस्टॉल करती है।

### `install-minikube.sh`

लोकल Kubernetes क्लस्टर चलाने के लिए Minikube इंस्टॉल करती है।

### `install-ml.sh`

मशीन लर्निंग फ़्रेमवर्क के लिए विभिन्न Docker इमेज पुल करती है।

### `install-models.sh`

Ollama के लिए AI मॉडल इंस्टॉल और प्रबंधित करती है।

### `install-mongodb.sh`

MongoDB Community Edition इंस्टॉल करती है।

### `install-node.sh`

Node.js और संबंधित टूल इंस्टॉल करती है।

### `install-nvidia-docker.sh`

Docker कंटेनरों में GPU समर्थन सक्षम करने के लिए nvidia-docker इंस्टॉल करती है।

### `install-nvidia.sh`

प्रोप्राइटरी NVIDIA ग्राफ़िक्स ड्राइवर इंस्टॉल करती है।

### `install-nvim.sh`

Neovim और उसके कॉन्फ़िगरेशन इंस्टॉल करती है।

### `install-nvm.sh`

Node Version Manager (nvm) इंस्टॉल करती है। ### `install-packages.sh`

पैकेज इंस्टॉल करने की एक सामान्य स्क्रिप्ट।

### `install-pia.sh`

Private Internet Access VPN क्लाइंट इंस्टॉल करती है।
macOS पर केवल Homebrew cask `private-internet-access` का उपयोग होता है (dmg विकल्प नहीं)।

### `install-post-macos-upgrade.sh`

बड़े macOS अपग्रेड के बाद Homebrew ठीक करने के लिए चलाई जाने वाली स्क्रिप्ट।

### `install-qgc.sh`

QGroundControl इंस्टॉल करती है।

### `install-quicktile.sh`

XFCE के लिए टाइलिंग विंडो मैनेजर `quicktile` इंस्टॉल करती है।

### `install-rkt.sh`

CoreOS का कंटेनर रनटाइम `rkt` इंस्टॉल करती है।

### `install-rpi-os.sh`

SD कार्ड पर Raspberry Pi OS इमेज लिखती है।

### `install-rstudio.sh`

R और RStudio इंस्टॉल करती है।

### `install-ruby.sh`

Ruby इंस्टॉल करती है।

### `install-rust.sh`

Rust प्रोग्रामिंग भाषा इंस्टॉल करती है।

### `install-samba.sh`

Samba इंस्टॉल और कॉन्फ़िगर करती है।

### `install-scoop.ps1`

(Windows) Scoop पैकेज मैनेजर इंस्टॉल करती है।

### `install-shiftit.sh`

macOS के लिए विंडो मैनेजर ShiftIt इंस्टॉल करती है।

### `install-sound.sh`

SystemEQ इंस्टॉल करती है, जो एक मुफ़्त ओपन-सोर्स सिस्टम-वाइड पैरामीट्रिक EQ है (SoundSource की जगह लेता है); macOS 14.4 से पहले के संस्करणों पर BlackHole जोड़ती है।

### `install-sphinx.sh`

Sphinx और उसके एक्सटेंशन इंस्टॉल करती है। ### `install-ssh-keys.sh`

एन्क्रिप्टेड स्रोत से SSH कुंजियाँ इंस्टॉल करती है।

### `install-ssh.ps1`

(Windows) OpenSSH इंस्टॉल और कॉन्फ़िगर करती है।

### `install-ssh.sh`

OpenSSH और SSH सर्वर इंस्टॉल करती है।

### `install-sshfs.sh`

SSH पर दूरस्थ फ़ाइलसिस्टम माउंट करने के लिए `sshfs` इंस्टॉल करती है।

### `install-ssmtp.sh`

ईमेल भेजने के लिए `ssmtp` इंस्टॉल और कॉन्फ़िगर करती है।

### `install-stylelint.sh`

CSS और PostCSS की लिंटिंग के लिए `stylelint` इंस्टॉल करती है।

### `install-sublime.sh`

Sublime Text और अनुशंसित पैकेज इंस्टॉल करती है।

### `install-tailscale.sh`

ज़ीरो-कॉन्फ़िग VPN Tailscale इंस्टॉल करती है।

### `install-tensorflow.sh`

TensorFlow इंस्टॉल करती है।

### `install-thefuck.sh`

कमांड-लाइन त्रुटि सुधारने वाला टूल `thefuck` इंस्टॉल करती है।

### `install-tlp.sh`

लैपटॉप पावर प्रबंधन के लिए TLP इंस्टॉल करती है।

### `install-travis.sh`

Travis CI कमांड-लाइन टूल इंस्टॉल करती है।

### `install-typescript.sh`

TypeScript इंस्टॉल करती है।

### `install-ufw.sh`

UFW (Uncomplicated Firewall) इंस्टॉल और कॉन्फ़िगर करती है।

### `install-vagrant.sh`

Vagrant और VirtualBox इंस्टॉल करती है।

### `install-veracrypt.sh`

VeraCrypt डिस्क एन्क्रिप्शन सॉफ़्टवेयर इंस्टॉल करती है। अप्रचलित (Deprecated): इसके बजाय 1Password
का उपयोग करें। केवल opt-in लेगेसी के रूप में रखी गई है।

### `install-vim.py`

अनुकूलित Vim कॉन्फ़िगरेशन इंस्टॉल करने वाली Python स्क्रिप्ट।

### `install-vpn.sh`

NordVPN, NordLocker और NordPass इंस्टॉल करती है (डिफ़ॉल्ट)। Proton ऐप्स अप्रचलित हैं और केवल `-p` के साथ इंस्टॉल होते हैं।

### `install-vscode.sh`

Visual Studio Code और एक्सटेंशन की सूची इंस्टॉल करती है।

### `install-yubikey.sh`

YubiKey Manager और Authenticator एप्लिकेशन इंस्टॉल करती है।

### `install-zfs-quotas.sh`

उपयोगकर्ताओं और डेटासेट के लिए ZFS कोटा कॉन्फ़िगर करती है।

### `install-zotero.sh`

Zotero रेफ़रेंस मैनेजर इंस्टॉल करती है।

### `migrate-python-pin.sh`

किसी रिपॉज़िटरी को केवल-Python 3.13 मानक (`r-cto-dev195-tool-versions`) पर ले जाती है:
`.tool-versions`, `python-version-file` के साथ `setup-python`, कोई Python मैट्रिक्स नहीं,
कोई `lfs: true` नहीं, और `.pre-commit-config.yaml` में `python3.13`। डिफ़ॉल्ट रूप से ड्राई रन;
`-y` लागू करता है। [docs/migrate-python-pin.md](docs/migrate-python-pin.md) देखें।

### `remove-homebrew-ci.sh`

किसी रिपॉज़िटरी के GitHub Actions workflows से Homebrew हटाती है: `setup-homebrew` हटाती है, `brew install hadolint` को पिन किए गए, sha256-सत्यापित रिलीज़ डाउनलोड से और `brew install shellcheck` को सीधे `shellcheck --version` से बदलती है। डिफ़ॉल्ट रूप से ड्राई रन; `-y` लागू करता है। [docs/remove-homebrew-ci.md](docs/remove-homebrew-ci.md) देखें।

### `bump-submodule-pointers.sh`

अम्ब्रेला रिपॉज़िटरी (जैसे `tne-ai/src`) में पिछड़ चुके सबमॉड्यूल पॉइंटर को हर सबमॉड्यूल के `origin/main` पर ले जाती है। यह श्रृंखला को गहराई-प्रथम चलती है (leaf, parent, umbrella), इसलिए `rich` में बदलाव से `user` और `src` भी बम्प होते हैं। यह वह कमिट लॉग प्रिंट करती है जिसे वह बम्प करेगी। डिफ़ॉल्ट रूप से ड्राई रन; `-y` एक अस्थायी worktree से एक `chore/bump-submodule-pointers-*` ब्रांच push करता है और बिना AI एट्रिब्यूशन के एक PR खोलता है। यह कभी मर्ज नहीं करती: `cto-dev11-merge-pr.sh` का उपयोग करें। नेस्टेड-रिपॉज़िटरी PR को अम्ब्रेला PR से पहले मर्ज होना चाहिए। [docs/bump-submodule-pointers.md](docs/bump-submodule-pointers.md) देखें।

### `pin-tool-versions-ci.sh`

`.tool-versions` में shellcheck, bats और markdownlint-cli को पिन करती है और GitHub Actions workflows में उनके apt/npm इंस्टॉल को एक SHA-पिन किए गए `jdx/mise-action` चरण से बदलती है, ताकि CI और लैपटॉप एक ही वर्ज़न चलाएँ। अन्य पैकेजों के साथ मिले हुए टूल के बारे में चेतावनी दी जाती है और उन्हें छोड़ दिया जाता है; macOS workflows छोड़ दिए जाते हैं। डिफ़ॉल्ट रूप से ड्राई रन; `-y` लागू करता है। "Install hadolint and shellcheck" चरण पर `remove-homebrew-ci.sh` के साथ ओवरलैप है: पहले उसे चलाएँ। [docs/pin-tool-versions-ci.md](docs/pin-tool-versions-ci.md) देखें।

### `sync-model.sh`

समेकित मॉडल-सिंक एंट्री पॉइंट — पुराने `litellm-sync.sh`,
`sync-lms.sh`, `sync-lls.sh` और `install-lmstudio-model.sh` की जगह लेता है। एक ही पास में यह:

- **क्लाउड सिंक:** लाइव प्रोवाइडर API (OpenAI-संगत, Anthropic-संगत,
  Gemini, और `api-keys.yaml` में `discover_all: true` वाला कोई भी प्रोवाइडर) को क्वेरी करता है,
  हर प्रोवाइडर के मॉडल टियर तय करता है (पैटर्न मैच → LLM जज → वर्ज़न वाला
  डिफ़ॉल्ट), और परिणामों को `~/.config/litellm/config.yaml` में upsert करता है।
- **लोकल सिंक:** पहले से डाउनलोड किए गए LM Studio (`lms/*`) और
  llama-server (`lls/*`) मॉडल को उसी कॉन्फ़िग में पंजीकृत करता है, आकार-क्रम वाली
  फ़ॉलबैक श्रृंखला के साथ, और (जब तक `-n` न दिया जाए) `lms load --estimate-only` हार्डवेयर
  फ़िट जाँच से नियंत्रित टियर वाले कैटलॉग का उपयोग करके नए लोकल मॉडल
  वेट डाउनलोड करता है।

इसे `start-ai.sh` (`-n` के साथ, ताकि हर स्टैक स्टार्ट पर केवल मॉडल
नाम रिफ़्रेश हों — कोई डाउनलोड नहीं) और `install-ai.sh` (`-n` के बिना,
ताकि पहली बार इंस्टॉल पर लोकल मॉडल वेट भी पुल हों) द्वारा स्वतः कॉल किया जाता है। इसे
`install-litellm.sh` द्वारा परोक्ष रूप से भी सोर्स किया जाता है, जो हर रन पर `sync-model.sh` द्वारा लिखी गई
`model-cache.env` फ़ाइल पढ़ता है ताकि उसके अपने
हार्डकोड किए गए मॉडल-नाम फ़ॉलबैक ताज़ा रहें।

मुख्य फ़्लैग:

- `-L` — केवल-लोकल: क्लाउड सिंक छोड़ें, केवल LM Studio/llama-server सिंक चलाएँ।
- `-n` — नो-डाउनलोड: केवल पहले से डाउनलोड किए गए लोकल मॉडल पंजीकृत करें (वेट
  डिफ़ॉल्ट रूप से डाउनलोड होते हैं)।
- `-l` — सूची मोड: कॉन्फ़िग बदले बिना उपलब्ध/कॉन्फ़िगर किए गए मॉडल प्रिंट करें।
- `-f` — फ़ोर्स: 7-दिन के क्लाउड-प्रोवाइडर कैश को बायपास करें।
- `-0` से `-5` तक — आकार के अनुसार लोकल मॉडल टियर शामिल करें (xsmall..mega); `-a`
  सिस्टम मेमोरी के अनुसार स्वचालित टियर चयन को टॉगल करता है (डिफ़ॉल्ट रूप से चालू)।

```bash
# Refresh cloud + local model names only, no local downloads (what start-ai.sh runs)
./sync-model.sh -n

# Local-only: sync/register LM Studio + llama-server models, download weights for
# whatever tiers fit this machine's memory
./sync-model.sh -L

# See what would be synced without changing litellm's config.yaml
./sync-model.sh -l
```

## Claude Code GitHub Actions इंटीग्रेशन

यह रिपॉज़िटरी Claude Code के साथ एकीकृत है, जो एक AI असिस्टेंट है और GitHub issues तथा pull requests में मदद कर सकता है। Claude उल्लेखों (mentions) का उत्तर दे सकता है, कोड की समीक्षा कर सकता है, और आपकी रिपॉज़िटरी में सीधे बदलाव लागू कर सकता है।

### Claude Actions का उपयोग कैसे करें

#### 1. @claude मेंशन

आप इनमें `@claude` का उल्लेख कर सकते हैं:

- Issue कमेंट
- Pull request कमेंट
- नया issue बनाते समय issue बॉडी
- Pull request रिव्यू कमेंट

उदाहरण:

```text
@claude Can you help me fix the installation script for Docker?
```

#### 2. स्वचालित Pull Request समीक्षा

Claude pull request खुलने या अपडेट होने पर उसकी स्वतः समीक्षा करता है। समीक्षा इन पर केंद्रित होती है:

- कोड की गुणवत्ता और सर्वोत्तम प्रथाएँ
- संभावित बग या सुरक्षा समस्याएँ
- सुधार के सुझाव
- मौजूदा कोडबेस के साथ संगति

#### 3. स्वचालित Issue ट्रायाज

नए issue बनने पर, Claude उनके ट्रायाज में इस तरह मदद कर सकता है:

- issue विवरण का विश्लेषण करना
- लेबल या प्राथमिकताएँ सुझाना
- प्रारंभिक उत्तर या स्पष्टीकरण देना
- संबंधित issue या दस्तावेज़ीकरण पहचानना

#### 4. सुरक्षा समीक्षा ट्रिगर

Claude इनके लिए उन्नत सुरक्षा समीक्षा करता है:

- शेल स्क्रिप्ट (`.sh` फ़ाइलें)
- सीक्रेट या क्रेडेंशियल वाली फ़ाइलें
- `.env` फ़ाइलें और एनवायरनमेंट कॉन्फ़िगरेशन
- सुरक्षा की दृष्टि से संभावित रूप से महत्वपूर्ण कोई भी फ़ाइल

#### 5. Issue को claude-code[bot] असाइन करना

Claude से काम करवाने के लिए आप issue को `claude-code[bot]` उपयोगकर्ता असाइन कर सकते हैं। यह इनके लिए उपयोगी है:

- बग फ़िक्स
- दस्तावेज़ीकरण अपडेट
- कोड रीफ़ैक्टरिंग
- फ़ीचर इम्प्लीमेंटेशन

Claude को किसी issue पर असाइन करने के लिए:

1. Issue खोलें
2. साइडबार में "Assignees" पर क्लिक करें
3. "claude-code[bot]" खोजें और चुनें

### त्वरित संदर्भ तालिका

| ट्रिगर                 | कार्रवाई                       | उदाहरण                                       |
| ---------------------- | ------------------------------ | -------------------------------------------- |
| issue/PR में `@claude` | Claude उल्लेख का उत्तर देता है | `@claude Can you explain this function?`     |
| नया PR खुला            | स्वचालित कोड समीक्षा           | Claude बदलावों की स्वतः समीक्षा करता है      |
| नया issue बनाया गया    | स्वचालित ट्रायाज               | Claude विश्लेषण करता है और लेबल सुझा सकता है |
| शेल स्क्रिप्ट संशोधित  | सुरक्षा समीक्षा                | `.sh` फ़ाइलों की उन्नत समीक्षा               |
| `.env` फ़ाइल बदली      | सुरक्षा अलर्ट                  | Claude उजागर सीक्रेट की जाँच करता है         |
| claude-code[bot] असाइन | Claude issue पर काम करता है    | बदलाव लागू करने के लिए बॉट असाइन करें        |

### Workflow कॉन्फ़िगरेशन

Claude Actions `.github/workflows/` में GitHub Actions workflows के माध्यम से कॉन्फ़िगर किए जाते हैं:

- `claude.yml` - @claude मेंशन और असाइनमेंट के लिए मुख्य workflow

ये workflows आधिकारिक `anthropics/claude-code-action` का उपयोग करते हैं और इनके लिए आपकी रिपॉज़िटरी सेटिंग्स में `ANTHROPIC_API_KEY` सीक्रेट कॉन्फ़िगर होना आवश्यक है।

## सर्विसेज़ केवल `compass.sh` के माध्यम से शुरू होती हैं

लॉगिन पर कोई भी tne सर्विस launchd या `brew services` के साथ पंजीकृत नहीं होती। `compass.sh`
`TNE_SERVICES=1` एक्सपोर्ट करता है और mlflow, litellm, postgres, redis तथा अन्य को
ज़रूरत पड़ने पर शुरू करता है (`brew services run`, जो लॉगिन पर ऑटो-स्टार्ट सक्षम नहीं करता)। tne-plugins के
SessionStart हुक सर्विसेज़ केवल तभी शुरू करते हैं जब `TNE_SERVICES=1` सेट हो।

<!-- markdownlint-disable-file MD060 -->
