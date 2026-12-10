bool isSafeReturnUrl(String? url) {
  if (url == null || url.trim().isEmpty) return false;
  final clean = url.trim();

  if (!clean.startsWith('/')) return false;
  if (clean.startsWith('//') || clean.startsWith('/\\')) return false;

  final pathPart = clean.split('?').first.split('#').first;
  if (pathPart.contains(':')) return false;

  return true;
}
