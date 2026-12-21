# LOCALLLM1

自宅PCで動くAIを、スマホのWebアプリから使うための一式です。

## [▶ AIを開く](https://satoshibjj.github.io/LOCALLLM1/)

上のページは画面だけです。AI本体は自分のPCで動くので、使うときはPCの電源を入れておきます。

## はじめに一度だけ

### 1. GitHub Pagesをオンにする
このリポジトリの **Settings → Pages → Branch** で `main` と `/ (root)` を選び、**Save**。数分で上のリンクが開きます。

### 2. PC（Windows 10/11）
1. 緑の **Code → Download ZIP** を押し、展開する
2. `setup.bat` をダブルクリックし、画面の質問に答える

デスクトップに `LOCALLLM1` フォルダができ、llama.cpp とモデル（約11〜30GB）が入ります。種類はPCの性能に合わせて提案します。

### 3. スマホ
1. Tailscaleアプリを入れ、**PCと同じアカウント**でログインしてオンにする
2. PCの画面で **設定 → スマホをつなぐ** を押し、QRコードをスマホのカメラで読む
3. 「ローカルネットワークへの接続」を聞かれたら許可する
4. ブラウザの共有メニューから **ホーム画面に追加**

iPhoneでは、ホーム画面のアプリとSafariで設定が別々に保存されます。ホーム画面から開いて未接続だったら、「設定」にアドレスと合言葉（PCの `api-key.txt`）を入れてください。

## ふだん
PCのデスクトップの「LOCALLLM1を起動」を開いておき、スマホで上のリンクかホーム画面のアイコンを開きます。

## 困ったとき
| 症状 | 確認すること |
|---|---|
| PCにつながりません | PCがスリープしていないか、起動の窓が開いているか、スマホのTailscaleがオンか |
| 返事が遅い | 「考える深さ」を浅いにする。または `setup.bat` で小さい種類を選ぶ |
| 途中で落ちる | GPUメモリ不足の可能性。`setup.bat` で小さい種類を選ぶ |

## 安全のために
- このリポジトリは公開です。`api-key.txt` は絶対に入れないでください。
- Tailscale Funnel（一般公開）は使いません。AIにつながるのは自分のTailscaleの端末だけです。
- モデルは拒否を減らした改変版です。内容の正しさは自分で確かめてください。

## 使っているもの
- モデル: [Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF](https://huggingface.co/Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF)（Apache-2.0）
- 画像を読む部品: [unsloth/Muse-Glimmer-1.5-30B-GGUF](https://huggingface.co/unsloth/Muse-Glimmer-1.5-30B-GGUF)
- 実行ソフト: [llama.cpp](https://github.com/ggml-org/llama.cpp)
