// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

class EmailLink {
  final Uri url;
  final String text;

  const EmailLink({required this.url, required this.text});

  @override
  bool operator ==(Object other) =>
      other is EmailLink && other.url == url && other.text == text;

  @override
  int get hashCode => Object.hash(url, text);
}
