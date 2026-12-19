# 東京ダンジョン探索・自由建築ゲーム（MVP）

東京の街を誇張したダンジョンを探索して素材を持ち帰り、拠点に自由に家を建てるローグライク。Godot 4（GDScript、2D、Compatibility レンダラー）で Web / iOS / Android 共通のロジックを持つ。

## 動かし方

1. Godot 4.7 以降をインストール
2. プロジェクトマネージャーで `project.godot` をインポート
3. F5 で実行（メインシーン: `scenes/main/main.tscn`）

### テスト

ロジック（インベントリ・マップ生成・探索・戦闘・建築・製作・セーブ）のテストをヘッドレスで実行する。失敗があると終了コード 1。

```bash
godot --headless --path . res://tests/test_runner.tscn
```

### ビルド

`export_presets.cfg` に Web / Android / iOS のプリセットがある。各プラットフォームのエクスポートテンプレートが必要。

```bash
godot --headless --path . --export-release "Web" build/web/index.html
```

- Web: スレッドなし版（`variant/thread_support=false`）のため、COOP/COEP ヘッダーなしの普通の静的ホスティングで動く。
- Android: `package/unique_name` を確認し、署名用キーストアをエディタ設定で指定する。
- iOS: `application/app_store_team_id` を設定し、生成された Xcode プロジェクトからビルドする。

## 遊び方

- **拠点**: 「建築」でパーツを選び、マスをタップでプレビュー → 同じマスを再タップで設置（マウスはホバーでプレビュー、クリックで設置）。「撤去」で素材の 50% を回収。
- **作業台**を設置すると「製作」で道具（斧・つるはし・鉄パイプ）を作れる。製作物は保管庫に入るので「保管庫」から持ち出す。
- **出発** → 街を選んで探索。マスをタップで移動（遠くのマスは自動移動。敵が近づくと停止）、隣接する敵・資源をタップで攻撃・採集。キーボードは矢印 / WASD、スペースで待機、I で持ち物。
- 改札（「出」）に戻って「帰還」すると、素材が保管庫に入る。HP が 0 になると探索中の持ち物（道具含む）をすべて失う。

## 構成

```
data/                ゲームコンテンツ（JSON、データ駆動）
  balance.json         HP・枠数・視界・撤去回収率などの調整値
  cities/              街（生成ルール・タイル・資源/敵の出現表）
  enemies/ items/ resources/ buildings/
scenes/              画面シーン（main / base / city_select / exploration）
scripts/
  game/                GameData（データ読込）・GameState（進行状態）・main（画面切替）
  exploration/         DungeonMap・MapGenerator・ExplorationRun（ターン処理）
  combat/              EnemyState・EnemyAI
  building/            BuildGrid（配置ルール）
  inventory/           Inventory（スロット制）・MaterialStorage（保管庫）
  save/                SaveManager・SaveStorage（保存先の抽象化）
  input/               TapInput（タッチ/マウス共通化）・InputActions（キー割当）
  ui/                  各画面の表示と入力（ロジックは上記クラスに委譲）
tests/               ヘッドレステスト
tools/subset_font.py 日本語フォントのサブセット生成
assets/fonts/        M PLUS 1p サブセット（SIL OFL 1.1、OFL.txt 参照）
```

### 設計メモ

- ゲームロジック（`exploration/` `combat/` `building/` `inventory/`）は `RefCounted` の純粋なクラスで、UI から独立してテストできる。
- 街の追加: `data/cities/cities.json` に `generator`・`tiles`・`resource_table`・`enemy_table` を書く。新しい地形生成ルールは `MapGenerator.generate` の `match` に分岐を追加する。`generator` を持たない街は「未解放」として表示だけされる。
- セーブ: `user://save_base.json`（拠点）と `user://save_run.json`（探索中）。Web では `user://` がブラウザの IndexedDB に保存される。全データに `version` を持たせ、`SaveManager._migrate` で将来の形式変更に対応する。設定画面からテキストでエクスポート / インポートできる。
- 探索中は毎ターン保存し、フォーカス喪失・アプリ中断・終了時にも保存する。再起動すると探索を再開する。
- 日本語テキストを追加したら `python3 tools/subset_font.py <MPLUS1p-Regular.ttf>` でフォントを作り直す（未収録の文字は表示されない）。

### MVP での解釈・仮決め

仕様書で未定義だった点は次のように決めた。いずれもデータで調整できる。

- 道具レシピ: 斧＝草×3、つるはし＝木材×2・草×2、鉄パイプ＝木材×1・鉄×2（素手で採れる草から始められ、道具を失っても詰まない）。
- 初期状態: 保管庫に木材×10・石×4・草×3、持ち物に斧とつるはし。
- 保管庫は常に使える（容量無制限）。収納箱は設置可能な設備で、タップすると保管庫を開く。
- 素手の攻撃力は 1、鉄パイプは 2。食料は HP を 2 回復。
- 壁は「床の境界にある床マス」に置くマス単位の壁とした。ドアは壁を置き換え、置き換えた壁の素材は回収率どおりに戻る。
- 秋葉原のギミック: エスカレーター（乗ると矢印方向へ 1 マス運ばれる）、ネオン看板のビル壁。
