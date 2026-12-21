# LOCALLLM1

自宅PCで動くAIを、スマホのWebアプリから使うための一式です。

## [▶ AIを開く](https://satoshibjj.github.io/LOCALLLM1/)

上のページは画面だけです。AI本体は自分のPCで動くので、使うときはPCの電源を入れておきます。

## はじめに一度だけ

### 1. GitHub Pagesをオンにする
このリポジトリの **Settings → Pages → Branch** で `main` と `/ (root)` を選び、**Save**。数分で上のリンクが開きます。

### 2. 自宅のPC

**Mac（Appleシリコン）**: 「ターミナル」に貼り付けてEnter

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/satoshibjj/LOCALLLM1/main/mac/setup.sh)"
```

**Windows 10/11**: 緑の **Code → Download ZIP** で保存して展開し、`setup.bat` をダブルクリック

デスクトップに `LOCALLLM1` フォルダができ、llama.cpp とモデル（約3〜30GB）が入ります。種類はPCの性能に合わせて選びます。メモリ8〜23GBのMacでは、30Bの代わりに軽い4Bモデル（約3GB）を使います。

Macでは画像生成も入れられます（macOS 15以降、約5GBダウンロード、変換後は約2GB）。あとから足すときは、同じコマンドをもう一度実行します。

### 3. スマホ
1. Tailscaleアプリを入れ、**PCと同じアカウント**でログインしてオンにする
2. PCの画面で **設定 → スマホをつなぐ** を押し、QRコードをスマホのカメラで読む
3. 「ローカルネットワークへの接続」を聞かれたら許可する
4. ブラウザの共有メニューから **ホーム画面に追加**

iPhoneでは、ホーム画面のアプリとSafariで設定が別々に保存されます。ホーム画面から開いて未接続だったら、「設定」にアドレスと合言葉（PCの `api-key.txt`）を入れてください。

## ふだん
PCでAIを起動しておき（Macは `LOCALLLM1` フォルダの `start.command`、Windowsはデスクトップの「LOCALLLM1を起動」）、スマホで上のリンクかホーム画面のアイコンを開きます。

## 画像を作る（Mac）
最初の画面で **画像を作る** を選び、作りたいものを書きます。日本語はPCのAIが英語に直してから描きます。英語で書くとそのまま使います。枚数の上限はありません。

メモリ8GBでは文章のAIと画像のAIを交代で動かすため、切り替えのたびに少し待ちます。サイズは512〜768ピクセルです。未成年を性的に描く指示は受け付けません。

## 困ったとき
| 症状 | 確認すること |
|---|---|
| PCにつながりません | PCがスリープしていないか（MacBookはふたを開けておく）、起動の窓が開いているか、スマホのTailscaleがオンか |
| 返事が遅い | 「考える深さ」を浅いにする。または セットアップをやり直して小さい種類を選ぶ |
| 画像の係につながりません | セットアップをやり直して「画像生成」を入れる |
| 途中で落ちる | メモリ不足の可能性。セットアップをやり直して小さい種類を選ぶ |

## 安全のために
- このリポジトリは公開です。`api-key.txt` は絶対に入れないでください。
- Tailscale Funnel（一般公開）は使いません。AIにつながるのは自分のTailscaleの端末だけです。
- モデルは拒否を減らした改変版です。内容の正しさは自分で確かめてください。

## 使っているもの
- モデル: [Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF](https://huggingface.co/Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF)（Apache-2.0）
- 軽いモデル: [Huihui-Qwen3.5-4B-abliterated-GGUF](https://huggingface.co/mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF)（Apache-2.0）
- 画像を読む部品: [unsloth/Muse-Glimmer-1.5-30B-GGUF](https://huggingface.co/unsloth/Muse-Glimmer-1.5-30B-GGUF)
- 画像モデル: [SD-Turbo](https://huggingface.co/stabilityai/sd-turbo)（Stability AIのライセンス）
- 実行ソフト: [llama.cpp](https://github.com/ggml-org/llama.cpp)、[stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp)
