# 問題セットの形式

問題セットは JSON か CSV（どちらもUTF-8）のファイルで、アプリの「問題セット」タブから取り込む。
見本は [sample.json](sample.json) と [sample.csv](sample.csv)。

問題セットそのものは、著作権の扱いが絡むためリポジトリに含めない。
手元に置く場合は `question_sets/` に入れる（`.gitignore` 済み）。

## 記録の引き継ぎ

- 回答の記録は、セットの `id` と問題の `id` に結びつく。文を直すときは `id` を変えない。
- 選択肢の番号も記録に残る。選択肢の順番や正解を変えるときは、別の `id` の問題にする。
- 同じ `id` のセットを取り込むと更新になる。中断中の模試は破棄される。

## JSON

| 項目 | 必須 | 内容 |
|---|---|---|
| `format` | ○ | `kentei-question-set` |
| `formatVersion` | ○ | `1` |
| `id` | ○ | 半角の英小文字・数字・`-`・`_`、64文字まで |
| `title` | ○ | 検定の名前 |
| `description`、`version` | | 説明と版 |
| `exam` | | 模試の設定（下の表） |
| `genres` | | ジャンルの並び。模試はこの順に出題する |
| `questions` | ○ | 問題の一覧 |

`exam` の項目。どれも省略でき、アプリの中でも変えられる。

| 項目 | 省略時 | 内容 |
|---|---|---|
| `timeLimitMinutes` | 60 | 制限時間（分） |
| `questionCount` | 40 | 出題数 |
| `passingPercent` | 70 | 合格ライン（%） |
| `passingIsEstimate` | false | 合格ラインが公表されておらず、目安であるとき true |
| `scoring` | `exact` | `exact` は完全一致のみ正解。`partial` は複数選択に部分点をつける |

部分点は「（選んだ正解の数 − 選んだ誤りの数）÷ 正解の数」で、0より下にはならない。

`genres` の項目は `name` と `examCount`（本番でそのジャンルから出る数、省略可）。
`examCount` があると、模試の出題数をその比率で割り振る。

`questions` の項目。

| 項目 | 必須 | 内容 |
|---|---|---|
| `id` | ○ | セットの中で重ならない文字列 |
| `genre` | ○ | ジャンルの名前 |
| `text` | ○ | 問題文 |
| `choices` | ○ | 2〜10個。文字列か、`text` と `explanation`（その選択肢の解説） |
| `answers` | ○ | 正解の番号の一覧。1から数える |
| `multiple` | | true でチェックボックスになる。省略時は、正解が2つ以上なら true |
| `explanation` | | 全体の解説 |
| `source` | | 出典や参考 |
| `image` | | Base64の画像（`data:image/png;base64,` が付いていてもよい） |
| `shuffleChoices` | | 「上記すべて」のように順番に意味があるとき false |

選択肢の順番は出題のたびに変わるため、解説では「1番は」のように番号で呼ばない。

## CSV

1行目に列名を書く。必須の列は `id`、`genre`、`text`、`choice1`、`choice2`、`answers`。

- 選択肢は `choice1`〜`choice10`、その解説は `explanation1`〜`explanation10`
- `answers` は `2` や `1,3` のように書く
- ほかに `multiple`、`explanation`、`source`、`image`、`shuffleChoices` が使える
- Excelでは「CSV UTF-8（コンマ区切り）」で保存する

CSVには模試の設定を書けないため、取り込んだ後にアプリの中で設定する。

## 文中の書式

問題文、選択肢、解説では、`` ` `` で囲んだ部分と、```` ``` ```` の行で囲んだ部分がコードとして表示される。
