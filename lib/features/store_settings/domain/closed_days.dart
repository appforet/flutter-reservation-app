import 'package:reservation_app/core/time/jst.dart';

/// [date] を休業日に追加できるか（要件 50）。過去の日付（今日より前）は追加できない。
/// 今日は追加できる。
bool canAddClosedDate(JstDate date, {required JstDate today}) =>
    !date.isBefore(today);

/// お客さんのホーム・お店の画面に出す休業日（臨時休業）の範囲の日数。今日から
/// この日数後の日まで（#33 要件 10）。ホームの今日の空き時間の休業日も、同じ範囲で
/// 読む（同じ購読を使う）。
///
/// 予約を受け付ける期間（予約の決まりの設定）とは別に持つ。お店の画面はログインして
/// いない人にも出し、その人は予約の決まりの設定を読めない（#112 技術的な決定 1）ため。
const upcomingClosedDaysAhead = 30;

/// 休業日を、早い順に並べる。
List<JstDate> sortedClosedDates(Set<JstDate> dates) => [...dates]..sort();
