import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Patients', 'Visits and diagnoses', 'Overdue visits and diagnoses', 'Prescriptions', 'Overdue prescriptions', 'Reports and attachments', 'Consent forms', 'Consent forms by status'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Patients':
      final rows = [for (final x in await Store.sorted(tPatient)) if (true) [x.s('no'), x.s('name'), x.s('age'), x.s('gender'), x.s('bloodGroup'), x.s('address'), x.s('mobile')]];
      return ReportTable(name, ['No', 'Name', 'Age', 'Gender', 'Blood group', 'Address', 'Mobile'], rows, notes: []);
    case 'Visits and diagnoses':
      final rows = [for (final x in await Store.sorted(tVisit)) if (r.has(x.s('visitDate'))) [x.s('no'), x.s('patientName'), d(x, 'visitDate'), x.s('doctor'), x.s('complaint'), x.s('diagnosis'), x.s('outcome')]];
      return ReportTable(name, ['No', 'Patient', 'Visit date', 'Doctor', 'Complaint', 'Diagnosis', 'Outcome'], rows, notes: []);
    case 'Overdue visits and diagnoses':
      final rows = [for (final x in await Store.sorted(tVisit)) if (r.has(x.s('visitDate')) && (visitAlert(x) == 3)) [x.s('no'), x.s('patientName'), d(x, 'visitDate'), x.s('doctor'), x.s('complaint'), x.s('diagnosis'), x.s('outcome')]];
      return ReportTable(name, ['No', 'Patient', 'Visit date', 'Doctor', 'Complaint', 'Diagnosis', 'Outcome'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Prescriptions':
      final rows = [for (final x in await Store.sorted(tRx)) if (r.has(x.s('rxDate'))) [x.s('patientName'), d(x, 'rxDate'), x.s('drug'), x.s('dose'), x.s('duration'), d(x, 'refillDate')]];
      return ReportTable(name, ['Patient', 'Rx date', 'Drug', 'Dose', 'Duration', 'Refill date'], rows, notes: []);
    case 'Overdue prescriptions':
      final rows = [for (final x in await Store.sorted(tRx)) if (r.has(x.s('rxDate')) && (rxAlert(x) == 3)) [x.s('patientName'), d(x, 'rxDate'), x.s('drug'), x.s('dose'), x.s('duration'), d(x, 'refillDate')]];
      return ReportTable(name, ['Patient', 'Rx date', 'Drug', 'Dose', 'Duration', 'Refill date'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Reports and attachments':
      final rows = [for (final x in await Store.sorted(tReport)) if (r.has(x.s('reportDate'))) [x.s('patientName'), d(x, 'reportDate'), x.s('kind'), x.s('link'), x.s('remarks')]];
      return ReportTable(name, ['Patient', 'Report date', 'Kind', 'Link', 'Remarks'], rows, notes: []);
    case 'Consent forms':
      final rows = [for (final x in await Store.sorted(tConsent)) if (r.has(x.s('consentDate'))) [x.s('patientName'), d(x, 'consentDate'), x.s('purpose'), x.s('status')]];
      return ReportTable(name, ['Patient', 'Consent date', 'Purpose', 'Status'], rows, notes: []);
    case 'Consent forms by status':
      final rs = [for (final x in await Store.list(tConsent)) if (r.has(x.s('consentDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
