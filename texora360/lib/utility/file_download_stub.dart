import 'dart:typed_data';

/// Non-web fallback for [downloadViaBrowser] — there is no browser to hand
/// the URL to, so the caller falls back to fetching the bytes itself.
bool downloadViaBrowser(String url, String fileName) => false;

/// Non-web fallback for [printViaBrowser] — no browser print dialog, so the
/// caller saves the file instead.
bool printViaBrowser(Uint8List bytes, String mimeType) => false;
