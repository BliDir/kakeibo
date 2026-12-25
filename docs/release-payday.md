# Kakeibo Payday Periods: release handoff

For the owner, before submitting the release to App Store Connect. Draft: check the wording and the version number. Verification results are in [`verification-payday.md`](verification-payday.md).

## App Privacy label: stays "Data Not Collected"

- The payday setting is stored in the ledger's own store on the iPhone, protected and backed up with it. Nothing is sent anywhere.
- No new SDKs, no network code, no new permissions and no new required-reason APIs: `App/PrivacyInfo.xcprivacy` is unchanged since v1.2.

So keep **Data Not Collected** and **no tracking**.

## What's New in This Version

### 日本語

給料日から給料日までを「1か月」として管理できるようになりました。
・設定の「月の開始日」で、1日〜31日または月末を選べます。25日を選ぶと、12月25日〜1月24日が「1月分」になります。
・家計簿、集計、予算、アラート、支出の分析、CSVの書き出しが、すべて選んだ期間に合わせて変わります。
・設定済みの予算は、新しい期間に引き継がれます。切り替えただけでアラートが届くことはありません。
・土日や祝日でも開始日は動きません。31日など、その日がない月は月末から始まります。
・初期設定は今までどおり「1日」です。変更しなければ、これまでと同じように使えます。
・データはこのiPhoneの中だけに保存され、外部には送信されません。

### English

New: plan your money from payday to payday.
• In Settings, choose when your month starts: any day from the 1st to the 31st, or the last day of the month. With the 25th, 25 December to 24 January is your January period.
• The ledger, summary, budget, alerts, spending analysis and CSV export all follow the period you choose.
• Your current budget moves to the new period, and switching never sets off an alert.
• Weekends and holidays don't move the start day. In months without that date, the period starts on the last day.
• The default is still the 1st. If you don't change it, everything works as before.
• Everything stays on your iPhone. Nothing is sent anywhere.

## Real-device pass (owner)

Everything here was checked on the iOS simulator where it can be. These need a real iPhone:

1. **Update:** with v1.2 and your own ledger installed, install the new build from TestFlight. The ledger, budget and alert switch are as before, and Settings › Month starts on says 1st.
2. **Airplane mode:** turn it on (Wi-Fi off too), then set the 25th, check the preview, confirm, add an expense, open Summary and the export sheet, and set it back to the 1st. Everything works.
3. **Notification:** with budget alerts on and a payday set, add an expense that takes the budget past 80%. The app shows its banner. Then leave the app: Notification Center has one alert, without amounts or store names. Tapping it opens the current period.
4. **Midnight:** leave the app open on the ledger over the night before your period starts. In the morning it shows the new period.
5. **VoiceOver:** the month switcher reads "January period, 25 December to 24 January", and Settings' preview reads each period with weekdays.

## Before submitting

1. Set the version number in Xcode.
2. Merge the PD-07 pull request and let "Main to TestFlight" upload the build.
3. Do the real-device pass above.
4. In App Store Connect, paste the What's New text (ja and en), keep the privacy answers, and submit for review.
