/// provider の `retry` に渡す。失敗しても自動では読み直さず、画面の「再試行」で
/// 読み直す（要件 58）。
Duration? noRetry(int retryCount, Object error) => null;
