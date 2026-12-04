# 和茶鯖 導入・更新ツール(Windows)

`wacha-install.bat` をダブルクリックするだけで、和茶鯖に参加するための準備がすべて終わります。
サーバーの MOD が更新されたときも、同じファイルをもう一度実行すれば差分だけ更新されます。

## 参加者向けの手順

1. [Minecraft Launcher](https://www.minecraft.net/ja-jp/download) をインストールし、一度起動してログインしておきます。
2. [wacha-install.bat](https://github.com/wacha-minecraft/mc-config-pack/raw/main/installer/wacha-install.bat) を保存します(ブラウザで文字が表示された場合は、右クリック →「名前を付けてページを保存」)。
3. Minecraft Launcher を閉じてから、保存した `wacha-install.bat` をダブルクリックします。
   - 「Windows によって PC が保護されました」と表示された場合は「詳細情報」→「実行」を、「セキュリティの警告」と表示された場合は「実行」を押してください。
4. 「完了しました」と表示されたら、Minecraft Launcher を開き、プロファイル「和茶鯖」を選んで「プレイ」を押します。

## bat が行うこと

| 手順 | 内容 |
| --- | --- |
| 1. Java の確認 | Java 17 以上が見つからなければ、Eclipse Temurin 21 (JRE) を `%LOCALAPPDATA%\WachaMinecraft\java` に取得します。PC へのインストールや管理者権限は不要です。 |
| 2. Fabric Loader の導入 | `pack.toml` に書かれた Minecraft / Fabric のバージョンを読み、Fabric 公式のメタデータから公式ランチャーへバージョンを追加します。 |
| 3. プロファイル登録 | 公式ランチャーにプロファイル「和茶鯖」を追加します。ゲームフォルダは `%APPDATA%\.wacha-minecraft` で、普段の `.minecraft` の MOD とは混ざりません。メモリが 8GB 以上の PC では割り当てを 4GB にします。変更前の設定は `launcher_profiles.json.wacha-backup` に保存します。 |
| 4. MOD の導入・更新 | packwiz-installer でこのリポジトリのパックを同期します(クライアント用 MOD のみ)。 |

ログは `%LOCALAPPDATA%\WachaMinecraft\install.log` に残ります。

### Prism Launcher を使う場合

Prism のインスタンスフォルダ(`instance.cfg` がある場所)に bat を置いて実行すると、
Java の確認と MOD の同期だけを行います。Fabric はインスタンス側で追加してください。

### 終了コード

| コード | 意味 |
| --- | --- |
| 0 | 成功 |
| 1 | Java を用意できなかった |
| 2 | ダウンロード失敗 |
| 3 | packwiz による MOD 導入の失敗 |
| 4 | ランチャーが見つからない、または起動中のまま |
| 9 | 予期しないエラー |

## メンテナ向け

- 設定値(パック URL、プロファイル名など)は bat 内の「設定」ブロックにまとめています。
- Minecraft / Fabric のバージョンは `pack.toml` から実行時に読むため、バージョン更新時に bat を直す必要はありません。
- bat の先頭部分(PowerShell 開始マーカーより前)は ASCII のみにしてください。改行は CRLF のまま保存します(`.gitattributes` で変換を止めています)。
- `pack-sync` ワークフローが上書きするのは `pack.toml`・`index.toml`・`mods/` だけなので、このフォルダは同期で消えません。
