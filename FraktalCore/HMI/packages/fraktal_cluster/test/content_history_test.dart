import 'package:fraktal_cluster/fraktal_cluster.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 26);
  ContentHistory first(Map<String, Object?> content) => ContentHistory.of(
      ContentVersion(1, canonicalHash(content), 'p', 'a', at),
      content,
      const [],
      const {},
      const {},
      at);

  test('adopting an offer knows its past and survives storage', () {
    final before = first({'a': 1});
    final offer = ContentOffer.fromJson(ContentOffer.json(before));
    final adopted = ContentHistory.adopted(offer, at);
    expect(adopted.version.id, before.version.id);
    expect(adopted.known, contains(before.version.id));
    final stored = ContentHistory.fromJson(adopted.toJson())!;
    expect(stored.version.id, before.version.id);
    expect(stored.content, {'a': 1});
    expect(ContentHistory.fromJson(const {}), isNull);
  });

  test('the media a content names, wherever they stand', () {
    final image = 'ab' * 32, document = 'cd' * 32;
    expect(
        contentMediaOf({
          'layouts': {
            'Press': [
              {'imageRef': '$kContentRefPrefix$image'},
              {'imageRef': 'not-a-reference'},
            ]
          },
          'documents': [
            {'sha256': document}
          ],
        }).keys,
        {image, document});
  });

  test('a registry row past the end or of another shape ends the table', () {
    final values = <String, Object?>{
      'P/Panels/OwnerPath': 'P',
      'P/Panels/Count': 5,
      'P/Panels/Rows[0]/PanelId': 'x',
      'P/Panels/Rows[0]/Port': 'text',
    };
    final registry = panelRegistryOf(
        values, 'P', (i) => i == 1 ? 'P/Panels/Rows[0]' : null)!;
    expect(registry.rows.single.port, 0);
    expect(registry.capacity, 1);
    expect(panelRegistryOf(const {}, 'P', (_) => null), isNull);
  });
}
