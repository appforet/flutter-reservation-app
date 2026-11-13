import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_id.g.dart';

/// 店舗の ID（`stores/{storeId}`）。
///
/// MVP では店舗は固定の 1 件であり、その値はここにだけ書く。
@Riverpod(keepAlive: true)
String storeId(Ref ref) => 'demo-store';
