import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tPatient = 'patient';
const tVisit = 'visit';
const tRx = 'rx';
const tReport = 'report';
const tConsent = 'consent';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tPatient, tVisit, tRx, tReport, tConsent, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tPatient};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const patientGender = ['Male', 'Female', 'Other'];
const patientBloodgroup = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-', 'Unknown'];
const reportKind = ['Lab', 'Scan', 'Discharge', 'Other'];
const consentStatus = ['Given', 'Withdrawn'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specPatient = Spec(
  type: tPatient, title: 'Patient', plural: 'Patients', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('age', 'Age', FT.number),
    Fld('gender', 'Gender', FT.choice, opts: patientGender),
    Fld('bloodGroup', 'Blood group', FT.choice, opts: patientBloodgroup, def: 'Unknown'),
    Fld('address', 'Address', FT.text),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('emergency', 'Emergency', FT.text),
    Fld('insurance', 'Insurance', FT.text),
    Fld('allergies', 'Allergies', FT.text),
    Fld('conditions', 'Conditions', FT.text),
    Fld('surgeries', 'Surgeries', FT.text),
    Fld('familyHistory', 'Family history', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('age'), r.s('bloodGroup'), r.s('mobile')]),
  numberPrefix: 'PID',
  beforeSave: patientBefore,
  children: [ChildDef(tVisit, 'patientId', 'Visits'), ChildDef(tRx, 'patientId', 'Prescriptions'), ChildDef(tReport, 'patientId', 'Reports')],
);

final specVisit = Spec(
  type: tVisit, title: 'Visit', plural: 'Visits and diagnoses', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('visitDate', 'Visit date', FT.date, req: true),
    Fld('doctor', 'Doctor', FT.text),
    Fld('complaint', 'Complaint', FT.text),
    Fld('diagnosis', 'Diagnosis', FT.text),
    Fld('treatment', 'Treatment', FT.multiline),
    Fld('outcome', 'Outcome', FT.text),
    Fld('nextVisit', 'Next visit', FT.date),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patientName'), r.s('diagnosis')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('visitDate')), r.s('doctor'), r.s('complaint')]),
  numberPrefix: 'VST',
  dateKey: 'visitDate',
  descending: true,
  alert: (r) => visitAlert(r),
);

final specRx = Spec(
  type: tRx, title: 'Prescription', plural: 'Prescriptions', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('rxDate', 'Rx date', FT.date, req: true),
    Fld('drug', 'Drug', FT.text, req: true),
    Fld('dose', 'Dose', FT.text),
    Fld('duration', 'Duration', FT.text),
    Fld('refillDate', 'Refill date', FT.date),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('patientName'), r.s('drug')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('rxDate')), r.s('dose'), r.s('duration')]),
  dateKey: 'rxDate',
  descending: true,
  alert: (r) => rxAlert(r),
);

final specReport = Spec(
  type: tReport, title: 'Report', plural: 'Reports and attachments', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('reportDate', 'Report date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: reportKind, def: 'Lab'),
    Fld('link', 'Link', FT.text),
    Fld('remarks', 'Remarks', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('patientName'), r.s('kind')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('reportDate')), r.s('link'), r.s('remarks')]),
  dateKey: 'reportDate',
  descending: true,
);

final specConsent = Spec(
  type: tConsent, title: 'Consent', plural: 'Consent forms', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('consentDate', 'Consent date', FT.date, req: true),
    Fld('purpose', 'Purpose', FT.text, req: true),
    Fld('status', 'Status', FT.choice, opts: consentStatus, def: 'Given'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('patientName'), r.s('purpose')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('consentDate')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'consentDate',
  descending: true,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tPatient: specPatient,
  tVisit: specVisit,
  tRx: specRx,
  tReport: specReport,
  tConsent: specConsent,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> patientBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['mobile'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tPatient)).any((x) => x.s('mobile').toLowerCase() == '${d['mobile'] ?? ''}'.toLowerCase())) {
      _say('This mobile already exists.');
      return null;
    }
  }
  return d;
}

int visitAlert(Rec r) {
  return dateAlert(r.s('nextVisit'), 7);
}

int rxAlert(Rec r) {
  return dateAlert(r.s('refillDate'), 5);
}