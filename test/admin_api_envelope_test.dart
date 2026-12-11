import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

// ApiClient opens the server's {success, data} envelope; the admin repository then looked for
// `data` and `success` inside what was left, so screens were empty and saves looked failed.
void main() {
  test('apiData reads an opened reply and a still-wrapped one', () {
    expect(apiData({'unassignedQueue': []}), {'unassignedQueue': []});
    expect(apiData({'success': true, 'data': {'a': 1}}), {'a': 1});
    expect(apiData([1, 2]), [1, 2]);
    expect(apiData(null), isNull);
  });

  test('apiOk is true for any reply ApiClient returned, unless it says otherwise', () {
    expect(apiOk({'id': 'x'}), isTrue);
    expect(apiOk(null), isTrue); // success with no data
    expect(apiOk({'success': true}), isTrue);
    expect(apiOk({'success': false}), isFalse);
  });
}
