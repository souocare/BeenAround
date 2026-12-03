/// Legal and attribution documents bundled with the application.
enum LegalDocument {
  privacyPolicy(
    title: 'Privacy Policy',
    assetPath: 'assets/legal/privacy_policy.md',
  ),
  termsOfUse(title: 'Terms of Use', assetPath: 'assets/legal/terms_of_use.md'),
  dataAttributions(
    title: 'Data Sources & Attributions',
    assetPath: 'assets/legal/data_attributions.md',
  ),
  manropeLicense(
    title: 'Manrope Font License',
    assetPath: 'assets/fonts/manrope/OFL.txt',
  );

  const LegalDocument({required this.title, required this.assetPath});

  final String title;
  final String assetPath;
  bool get isMarkdown => assetPath.endsWith('.md');
}
