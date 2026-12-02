import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Patients', const Color(0xFF2F6AE0), () => Perms.canRead(tPatient), () => EntityListScreen(spec: specPatient)),
      Module(Icons.receipt_long_rounded, 'Visits and diagnoses', const Color(0xFF2EA66B), () => Perms.canRead(tVisit), () => EntityListScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Prescriptions', const Color(0xFFF08A24), () => Perms.canRead(tRx), () => EntityListScreen(spec: specRx, prefill: {'rxDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Reports and attachments', const Color(0xFF8B6CF0), () => Perms.canRead(tReport), () => EntityListScreen(spec: specReport, prefill: {'reportDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Consent forms', const Color(0xFFE5484D), () => Perms.canRead(tConsent), () => EntityListScreen(spec: specConsent, prefill: {'consentDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tPatient)) (Icons.people_alt_rounded, 'Add patient', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specPatient)),
      if (Perms.canWrite(tVisit)) (Icons.receipt_long_rounded, 'Add visit', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      if (Perms.canWrite(tRx)) (Icons.inventory_2_rounded, 'Add prescription', const Color(0xFFF08A24), () => EntityEditScreen(spec: specRx, prefill: {'rxDate': dateStr(today())})),
      if (Perms.canWrite(tReport)) (Icons.event_note_rounded, 'Add report', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specReport, prefill: {'reportDate': dateStr(today())})),
      if (Perms.canWrite(tConsent)) (Icons.assignment_rounded, 'Add consent', const Color(0xFFE5484D), () => EntityEditScreen(spec: specConsent, prefill: {'consentDate': dateStr(today())})),

    ];
