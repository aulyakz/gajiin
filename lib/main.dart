import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'owner_report_pdf_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization note: $e');
  }
  runApp(const GajiinApp());
}

// ============================================================================
// TEMA & PALET WARNA (Warm Paper · Carbon · Signal Orange)
// ============================================================================

class AppColors {
  static const warmPaper = Color(0xFFF8F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF3F4F6);
  static const border = Color(0xFFE5E7EB);
  static const divider = Color(0xFFE5E7EB);

  static const carbon = Color(0xFF111827);
  static const carbonTop = Color(0xFF1F2937);
  static const carbonBottom = Color(0xFF111827);

  static const orange = Color(0xFFF05A19);
  static const orangeDark = Color(0xFFD94A0E);
  static const orangeSoft = Color(0xFFFFF2EC);
  static const orangeText = Color(0xFFD94A0E);
  static const orangeDeep = Color(0xFF9A3412);

  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF4B5563);
  static const textMuted = Color(0xFF9CA3AF);
}

// ============================================================================
// MODEL DATA & ATURAN BISNIS (Bagi Hasil 80% Mekanik : 20% Bengkel)
// ============================================================================

enum UserRole { mekanik, admin, owner }

extension UserRoleInfo on UserRole {
  String get label {
    switch (this) {
      case UserRole.mekanik:
        return 'Mekanik';
      case UserRole.admin:
        return 'Admin (Staff/Kasir)';
      case UserRole.owner:
        return 'Owner (Pemilik)';
    }
  }

  String get shortBadge {
    switch (this) {
      case UserRole.mekanik:
        return 'MEKANIK';
      case UserRole.admin:
        return 'ADMIN';
      case UserRole.owner:
        return 'OWNER';
    }
  }

  String get roleTag {
    switch (this) {
      case UserRole.mekanik:
        return 'ROLE 1';
      case UserRole.admin:
        return 'ROLE 2';
      case UserRole.owner:
        return 'ROLE 3';
    }
  }

  String get demoUsername {
    switch (this) {
      case UserRole.mekanik:
        return 'mekanik.andi';
      case UserRole.admin:
        return 'admin.gudangmotor';
      case UserRole.owner:
        return 'owner.bakhtiar';
    }
  }
}

class Mechanic {
  final String id;
  final String name;
  final String phone;
  final String specialty;
  final String username;
  final String password;
  final bool isActive;

  const Mechanic({
    required this.id,
    required this.name,
    required this.phone,
    required this.specialty,
    required this.username,
    this.password = '123456',
    this.isActive = true,
  });

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  Mechanic copyWith({
    String? name,
    String? phone,
    String? specialty,
    String? username,
    String? password,
    bool? isActive,
  }) {
    return Mechanic(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      specialty: specialty ?? this.specialty,
      username: username ?? this.username,
      password: password ?? this.password,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toFirestore() => {
    'id': id,
    'name': name,
    'phone': phone,
    'specialty': specialty,
    'username': username,
    'password': password,
    'isActive': isActive,
  };

  static Mechanic? fromFirestore(String id, Map<String, dynamic> data) {
    final name = (data['name'] as String?)?.trim() ?? '';
    final username = (data['username'] as String?)?.trim().toLowerCase() ?? '';
    if (name.isEmpty || username.isEmpty) return null;
    final rawPass = (data['password'] as String?)?.trim() ?? '';
    return Mechanic(
      id: id,
      name: name,
      phone: (data['phone'] as String?)?.trim() ?? '-',
      specialty: (data['specialty'] as String?)?.trim() ?? 'Servis Sepeda Motor',
      username: username,
      password: rawPass.isEmpty ? '123456' : rawPass,
      isActive: (data['isActive'] as bool?) ?? true,
    );
  }
}

// ============================================================================
// HELPER TANGGAL & PERIODE MINGGUAN (Senin – Minggu)
// ============================================================================

const List<String> kMonthNamesId = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const List<String> kMonthShortId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// Satu periode gaji mingguan bengkel (tanggal awal s.d. tanggal akhir).
class PayPeriod {
  /// Tanggal awal periode (tanpa jam).
  final DateTime start;

  /// Tanggal akhir periode sekaligus tanggal gajian (tanpa jam).
  final DateTime end;

  PayPeriod({required DateTime start, required DateTime end})
    : start = DateTime(start.year, start.month, start.day),
      end = DateTime(end.year, end.month, end.day);

  DateTime get _endExclusive => DateTime(end.year, end.month, end.day + 1);

  bool contains(DateTime moment) =>
      !moment.isBefore(start) && moment.isBefore(_endExclusive);

  /// Contoh: "13 – 19 Desember 2026" atau "30 Nov – 6 Desember 2026".
  String get label {
    final e = end;
    final endText = '${e.day} ${kMonthNamesId[e.month - 1]} ${e.year}';
    if (start.year != e.year) {
      return '${start.day} ${kMonthShortId[start.month - 1]} ${start.year} – $endText';
    }
    if (start.month != e.month) {
      return '${start.day} ${kMonthShortId[start.month - 1]} – $endText';
    }
    return '${start.day} – $endText';
  }

  /// Contoh: "13–19 DES 2026" atau "30 NOV–6 DES 2026".
  String get shortLabel {
    final e = end;
    final endText = '${e.day} ${kMonthShortId[e.month - 1]} ${e.year}';
    final startText = start.month == e.month && start.year == e.year
        ? '${start.day}'
        : '${start.day} ${kMonthShortId[start.month - 1]}';
    return '$startText–$endText'.toUpperCase();
  }

  /// Tanggal gajian (hari terakhir periode), contoh: "19 Desember 2026".
  String get payDateLabel =>
      '${end.day} ${kMonthNamesId[end.month - 1]} ${end.year}';

  @override
  bool operator ==(Object other) =>
      other is PayPeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

class ServiceTransaction {
  /// Selama durasi ini setelah diinput, label waktu ditampilkan "Baru saja".
  static const freshDuration = Duration(minutes: 1);

  final String id;

  /// Waktu transaksi jasa dicatat (sumber tunggal label tanggal & jam).
  final DateTime serviceAt;
  final String period;
  final String mechanicId;
  final String motorcycleInfo;
  final String serviceType;
  final int fee;

  const ServiceTransaction({
    required this.id,
    required this.serviceAt,
    required this.period,
    required this.mechanicId,
    required this.motorcycleInfo,
    required this.serviceType,
    required this.fee,
  });

  ServiceTransaction copyWith({
    DateTime? serviceAt,
    String? period,
    String? mechanicId,
    String? motorcycleInfo,
    String? serviceType,
    int? fee,
  }) {
    return ServiceTransaction(
      id: id,
      serviceAt: serviceAt ?? this.serviceAt,
      period: period ?? this.period,
      mechanicId: mechanicId ?? this.mechanicId,
      motorcycleInfo: motorcycleInfo ?? this.motorcycleInfo,
      serviceType: serviceType ?? this.serviceType,
      fee: fee ?? this.fee,
    );
  }

  // Pembagian hasil otomatis sesuai kesepakatan Bengkel Gudang Motor
  int get mechanicShare => (fee * 0.8).round();
  int get workshopShare => fee - mechanicShare;

  /// Contoh: "07 DES".
  String get dateLabel =>
      '${_twoDigits(serviceAt.day)} ${kMonthShortId[serviceAt.month - 1].toUpperCase()}';

  /// Jam input sesuai data, contoh: "08.15".
  String get clockLabel =>
      '${_twoDigits(serviceAt.hour)}.${_twoDigits(serviceAt.minute)}';

  /// Sisa waktu label "Baru saja", atau `null` bila sudah lewat 1 menit.
  Duration? freshRemaining(DateTime now) {

    final age = now.difference(serviceAt);
    if (age.isNegative || age >= freshDuration) return null;
    return freshDuration - age;
  }

  /// "Baru saja" selama < 1 menit sejak diinput, setelah itu jam input asli.
  String timeLabelAt(DateTime now) =>
      freshRemaining(now) != null ? 'Baru saja' : clockLabel;

  Map<String, dynamic> toFirestore() => {
    'id': id,
    'serviceAt': Timestamp.fromDate(serviceAt),
    'period': period,
    'mechanicId': mechanicId,
    'motorcycleInfo': motorcycleInfo,
    'serviceType': serviceType,
    'fee': fee,
    // Label tetap disimpan agar mudah dibaca langsung di Firebase Console.
    'dateLabel': dateLabel,
    'timeLabel': clockLabel,
    'createdAt': FieldValue.serverTimestamp(),
  };

  /// Mengembalikan `null` untuk dokumen seed versi lama (tanpa `serviceAt`)
  /// karena sudah digantikan seed baru ber-ID tetap.
  static ServiceTransaction? fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    var serviceAt = _toDateTime(data['serviceAt']);
    if (serviceAt == null) {
      // Format lama: hanya input Admin (dateLabel 'HARI INI') yang dipertahankan.
      if (data['dateLabel'] != 'HARI INI') return null;
      serviceAt = _toDateTime(data['createdAt']) ?? DateTime.now();
    }
    final fee = (data['fee'] as num?)?.toInt() ?? 0;
    if (fee <= 0) return null;
    final rawPeriod = data['period'] as String?;
    return ServiceTransaction(
      id: (data['id'] as String?) ?? docId,
      serviceAt: serviceAt,
      period: (rawPeriod != null && rawPeriod.isNotEmpty)
          ? rawPeriod
          : GajiinStore.resolvePeriodForDate(
              serviceAt,
              GajiinStore.seedPeriods,
            ).label,
      mechanicId: ((data['mechanicId'] as String?) ?? 'MKN-001').trim(),
      motorcycleInfo: ((data['motorcycleInfo'] as String?) ?? '').trim(),
      serviceType: ((data['serviceType'] as String?) ?? '').trim(),
      fee: fee,
    );
  }

  static DateTime? _toDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}

class WeeklyArchive {
  final PayPeriod payPeriod;
  final int serviceCount;
  final int totalFee;
  final bool isPaid;

  const WeeklyArchive({
    required this.payPeriod,
    required this.serviceCount,
    required this.totalFee,
    this.isPaid = true,
  });

  String get period => payPeriod.label;
  String get payDate => payPeriod.payDateLabel;
  int get mechanicShare => (totalFee * 0.8).round();
  int get workshopShare => totalFee - mechanicShare;
}

// ============================================================================
// STATE APLIKASI TERPUSAT (In-Memory + Sinkronisasi Firestore)
// ============================================================================

class GajiinStore extends ChangeNotifier {
  static const _collection = 'transactions';
  static const _mechanicsCollection = 'mechanics';

  /// Periode mingguan bawaan (seed), terbaru di urutan pertama.
  static final PayPeriod _period13To19Dec = PayPeriod(
    start: DateTime(2026, 12, 13),
    end: DateTime(2026, 12, 19),
  );
  static final PayPeriod _period7To13Dec = PayPeriod(
    start: DateTime(2026, 12, 7),
    end: DateTime(2026, 12, 13),
  );
  static final PayPeriod _period30NovTo6Dec = PayPeriod(
    start: DateTime(2026, 11, 30),
    end: DateTime(2026, 12, 6),
  );
  static final PayPeriod _period23To29Nov = PayPeriod(
    start: DateTime(2026, 11, 23),
    end: DateTime(2026, 11, 29),
  );

  /// Daftar periode seed awal (terbaru di urutan pertama).
  static final List<PayPeriod> seedPeriods = List.unmodifiable([
    _period13To19Dec,
    _period7To13Dec,
    _period30NovTo6Dec,
    _period23To29Nov,
  ]);

  /// Menghitung periode mingguan (7 hari) yang menaungi [moment].
  /// Jika [moment] sudah berada dalam salah satu [existingPeriods], periode
  /// tersebut dikembalikan. Jika telah melewati akhir periode sebelumnya (1 minggu),
  /// dibentuk periode 7 hari baru yang berkesinambungan tanpa tumpang tindih.
  static PayPeriod resolvePeriodForDate(
    DateTime moment,
    List<PayPeriod> existingPeriods,
  ) {
    final day = DateTime(moment.year, moment.month, moment.day);
    for (final p in existingPeriods) {
      if (p.contains(day)) return p;
    }

    final anchorAfterSeed = DateTime(
      _period13To19Dec.end.year,
      _period13To19Dec.end.month,
      _period13To19Dec.end.day + 1,
    );
    if (!day.isBefore(anchorAfterSeed)) {
      final dayOffset = DateTime.utc(day.year, day.month, day.day)
          .difference(
            DateTime.utc(
              anchorAfterSeed.year,
              anchorAfterSeed.month,
              anchorAfterSeed.day,
            ),
          )
          .inDays;
      final weekOffset = dayOffset ~/ 7;
      final start = DateTime(
        anchorAfterSeed.year,
        anchorAfterSeed.month,
        anchorAfterSeed.day + weekOffset * 7,
      );
      return PayPeriod(
        start: start,
        end: DateTime(start.year, start.month, start.day + 6),
      );
    }

    // Jika tanggal lebih awal dari periode seed paling lama, mundur per 7 hari.
    final oldestStart = _period23To29Nov.start;
    final daysBefore = DateTime.utc(
      oldestStart.year,
      oldestStart.month,
      oldestStart.day,
    ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
    final weeksBack = ((daysBefore - 1) ~/ 7) + 1;
    final start = DateTime(
      oldestStart.year,
      oldestStart.month,
      oldestStart.day - weeksBack * 7,
    );
    return PayPeriod(
      start: start,
      end: DateTime(start.year, start.month, start.day + 6),
    );
  }

  /// Daftar periode aktif (dinamis: dapat bertambah otomatis saat ada transaksi
  /// pada minggu baru), selalu terurut dari periode terbaru ke terlama.
  final List<PayPeriod> _payPeriods = List<PayPeriod>.from(seedPeriods);

  List<PayPeriod> get payPeriods => List.unmodifiable(_payPeriods);

  /// Periode paling terbaru yang sedang berjalan.
  PayPeriod get currentPeriod => _payPeriods.first;

  PayPeriod? periodByLabel(String label) {
    for (final p in _payPeriods) {
      if (p.label == label) return p;
    }
    return null;
  }

  int periodIndex(String label) {
    final idx = _payPeriods.indexWhere((p) => p.label == label);
    return idx == -1 ? _payPeriods.length : idx;
  }

  /// Memastikan periode yang menaungi [moment] tersedia di [_payPeriods].
  /// Jika [moment] melewati periode sebelumnya, periode baru otomatis dibuat
  /// dan disisipkan sesuai urutan kronologis (terbaru di atas).
  PayPeriod _ensurePeriodForDate(DateTime moment) {
    final resolved = resolvePeriodForDate(moment, _payPeriods);
    if (!_payPeriods.contains(resolved)) {
      _payPeriods.add(resolved);
      _payPeriods.sort((a, b) => b.start.compareTo(a.start));
    }
    return resolved;
  }

  void _ensurePeriodForTransaction(ServiceTransaction trx) {
    if (periodByLabel(trx.period) != null) return;
    _ensurePeriodForDate(trx.serviceAt);
  }

  GajiinStore() {
    _mechanics.addAll(_seedMechanics);
    _transactions.addAll(_seedTransactions);
    _sortTransactions();
    _initFirestoreSync();
  }

  /// Label periode untuk combobox (terbaru di urutan pertama).
  List<String> get periods => _payPeriods.map((p) => p.label).toList();

  // 7 mekanik bawaan Cabang Utama Jl. Prof. Dr. Hamka, Padang
  static const List<Mechanic> _seedMechanics = [
    Mechanic(
      id: 'MKN-001',
      name: 'Andi Saputra',
      phone: '0812 3456 7890',
      specialty: 'Matic & CVT',
      username: 'mekanik.andi',
    ),
    Mechanic(
      id: 'MKN-002',
      name: 'Budi Santoso',
      phone: '0812 9876 5432',
      specialty: 'Mesin & Tune Up',
      username: 'mekanik.budi',
    ),
    Mechanic(
      id: 'MKN-003',
      name: 'Candra Wijaya',
      phone: '0857 1122 3344',
      specialty: 'Kelistrikan & Injeksi',
      username: 'mekanik.candra',
    ),
    Mechanic(
      id: 'MKN-004',
      name: 'Dedi Kurniawan',
      phone: '0821 5566 7788',
      specialty: 'Servis Rem & Oli',
      username: 'mekanik.dedi',
      isActive: false,
    ),
    Mechanic(
      id: 'MKN-005',
      name: 'Eko Pratama',
      phone: '0813 4411 2299',
      specialty: 'Tune Up & Karburator',
      username: 'mekanik.eko',
    ),
    Mechanic(
      id: 'MKN-006',
      name: 'Fajar Hidayat',
      phone: '0822 7788 9900',
      specialty: 'Servis Rutin Motor',
      username: 'mekanik.fajar',
    ),
    Mechanic(
      id: 'MKN-007',
      name: 'Gilang Ramadhan',
      phone: '0852 6611 4433',
      specialty: 'Kaki-Kaki & Rantai',
      username: 'mekanik.gilang',
    ),
  ];

  final List<Mechanic> _mechanics = [];
  final Map<String, Mechanic> _localMechanics = {};
  final Set<String> _deletedMechanicIds = {};
  bool _mechanicsSeedChecked = false;

  static ServiceTransaction _seed(
    String id,
    DateTime serviceAt,
    PayPeriod period,
    String mechanicId,
    String motorcycleInfo,
    String serviceType,
    int fee,
  ) {
    return ServiceTransaction(
      id: id,
      serviceAt: serviceAt,
      period: period.label,
      mechanicId: mechanicId,
      motorcycleInfo: motorcycleInfo,
      serviceType: serviceType,
      fee: fee,
    );
  }

  // Data dummy transaksi jasa sepeda motor 4 periode mingguan (ID tetap).
  static final List<ServiceTransaction> _seedTransactions = [
    // ---- 23 – 29 November 2026 (Andi: 9 servis · Rp 1.100.000) ----
    _seed('TRX-001', DateTime(2026, 11, 23, 8, 30), _period23To29Nov, 'MKN-001', 'Honda Vario 125 · BA 2231 KA', 'Ganti Oli & Servis CVT', 120000),
    _seed('TRX-002', DateTime(2026, 11, 23, 10, 15), _period23To29Nov, 'MKN-002', 'Yamaha Jupiter Z1 · BA 6620 LB', 'Tune Up & Servis Injeksi', 140000),
    _seed('TRX-003', DateTime(2026, 11, 24, 9, 0), _period23To29Nov, 'MKN-001', 'Honda Beat · BA 5517 DC', 'Servis Rem & Ganti Kampas', 95000),
    _seed('TRX-004', DateTime(2026, 11, 24, 13, 20), _period23To29Nov, 'MKN-003', 'Suzuki Satria F150 · BA 3109 TF', 'Servis Kelistrikan & Cek Aki', 130000),
    _seed('TRX-005', DateTime(2026, 11, 25, 8, 45), _period23To29Nov, 'MKN-001', 'Yamaha NMAX 155 · BA 7745 GH', 'Tune Up & Servis Injeksi', 150000),
    _seed('TRX-006', DateTime(2026, 11, 25, 11, 10), _period23To29Nov, 'MKN-001', 'Honda Scoopy · BA 4402 JK', 'Ganti Oli & Cek Rem', 85000),
    _seed('TRX-007', DateTime(2026, 11, 26, 10, 0), _period23To29Nov, 'MKN-002', 'Honda Revo · BA 8834 MN', 'Perbaikan Mesin Ringan', 210000),
    _seed('TRX-008', DateTime(2026, 11, 26, 14, 30), _period23To29Nov, 'MKN-001', 'Honda PCX 160 · BA 1288 PQ', 'Tune Up & Ganti V-Belt', 180000),
    _seed('TRX-009', DateTime(2026, 11, 27, 9, 40), _period23To29Nov, 'MKN-001', 'Yamaha Mio S · BA 6051 RS', 'Servis Kelistrikan & Cek Aki', 110000),
    _seed('TRX-010', DateTime(2026, 11, 27, 15, 15), _period23To29Nov, 'MKN-003', 'Honda Supra GTR · BA 2970 UV', 'Perbaikan Spul & Kiprok', 175000),
    _seed('TRX-011', DateTime(2026, 11, 28, 8, 20), _period23To29Nov, 'MKN-001', 'Honda Genio · BA 3816 WX', 'Ganti Oli & Servis CVT', 75000),
    _seed('TRX-012', DateTime(2026, 11, 28, 13, 0), _period23To29Nov, 'MKN-001', 'Yamaha Aerox 155 · BA 9023 YZ', 'Perbaikan Mesin Ringan', 160000),
    _seed('TRX-013', DateTime(2026, 11, 29, 10, 30), _period23To29Nov, 'MKN-001', 'Kawasaki KLX 150 · BA 5148 AC', 'Servis Rantai & Gir', 125000),

    // ---- 30 Nov – 6 Desember 2026 (Andi: 7 servis · Rp 950.000) ----
    _seed('TRX-014', DateTime(2026, 11, 30, 8, 40), _period30NovTo6Dec, 'MKN-001', 'Honda Vario 160 · BA 4521 QX', 'Tune Up & Servis Injeksi', 130000),
    _seed('TRX-015', DateTime(2026, 11, 30, 11, 0), _period30NovTo6Dec, 'MKN-005', 'Yamaha RX-King · BA 1975 KB', 'Tune Up & Karburator', 160000),
    _seed('TRX-016', DateTime(2026, 12, 1, 9, 15), _period30NovTo6Dec, 'MKN-001', 'Honda Beat Street · BA 7302 CE', 'Ganti Oli & Cek Rem', 85000),
    _seed('TRX-017', DateTime(2026, 12, 1, 14, 0), _period30NovTo6Dec, 'MKN-002', 'Yamaha Lexi · BA 2648 DF', 'Ganti Oli & Servis CVT', 90000),
    _seed('TRX-018', DateTime(2026, 12, 2, 10, 20), _period30NovTo6Dec, 'MKN-001', 'Suzuki Nex II · BA 6187 EG', 'Perbaikan Mesin Ringan', 175000),
    _seed('TRX-019', DateTime(2026, 12, 3, 8, 50), _period30NovTo6Dec, 'MKN-001', 'Honda Scoopy · BA 7741 KL', 'Servis Rem & Ganti Kampas', 95000),
    _seed('TRX-020', DateTime(2026, 12, 3, 13, 35), _period30NovTo6Dec, 'MKN-005', 'Honda Win 100 · BA 3390 FH', 'Overhaul Karburator', 185000),
    _seed('TRX-021', DateTime(2026, 12, 4, 9, 30), _period30NovTo6Dec, 'MKN-001', 'Yamaha Fino · BA 5536 GJ', 'Servis Kelistrikan & Cek Aki', 140000),
    _seed('TRX-022', DateTime(2026, 12, 5, 10, 45), _period30NovTo6Dec, 'MKN-001', 'Honda CRF150L · BA 8812 HK', 'Overhaul Karburator & Rantai', 200000),
    _seed('TRX-023', DateTime(2026, 12, 5, 15, 10), _period30NovTo6Dec, 'MKN-002', 'Yamaha Vega Force · BA 4073 JL', 'Tune Up & Servis Injeksi', 135000),
    _seed('TRX-024', DateTime(2026, 12, 6, 9, 0), _period30NovTo6Dec, 'MKN-001', 'Honda ADV 160 · BA 1604 KM', 'Ganti Oli & Servis CVT', 125000),

    // ---- 7 – 13 Desember 2026 ----
    _seed('TRX-025', DateTime(2026, 12, 7, 8, 15), _period7To13Dec, 'MKN-001', 'Honda Vario 160 · BA 4521 QX', 'Ganti Oli & Servis CVT', 120000),
    _seed('TRX-026', DateTime(2026, 12, 7, 9, 30), _period7To13Dec, 'MKN-002', 'Yamaha NMAX 155 · BA 8812 RT', 'Tune Up & Servis Injeksi', 150000),
    _seed('TRX-027', DateTime(2026, 12, 8, 10, 45), _period7To13Dec, 'MKN-003', 'Honda Beat · BA 3308 EF', 'Servis Rem & Kelistrikan', 85000),
    _seed('TRX-028', DateTime(2026, 12, 8, 13, 10), _period7To13Dec, 'MKN-001', 'Yamaha Aerox 155 · BA 2910 AB', 'Perbaikan Mesin Ringan', 250000),
    _seed('TRX-029', DateTime(2026, 12, 9, 9, 0), _period7To13Dec, 'MKN-001', 'Honda PCX 160 · BA 6112 CD', 'Tune Up & Ganti V-Belt', 180000),
    _seed('TRX-030', DateTime(2026, 12, 10, 11, 20), _period7To13Dec, 'MKN-002', 'Honda Scoopy · BA 7741 KL', 'Ganti Oli & Cek Rem', 75000),
    _seed('TRX-031', DateTime(2026, 12, 11, 14, 5), _period7To13Dec, 'MKN-001', 'Honda Beat Street · BA 3308 EF', 'Servis Rem & Ganti Oli', 95000),
    _seed('TRX-032', DateTime(2026, 12, 12, 15, 40), _period7To13Dec, 'MKN-001', 'Yamaha Mio M3 · BA 5104 GH', 'Servis Kelistrikan & Cek Aki', 110000),
    _seed('TRX-033', DateTime(2026, 12, 12, 16, 15), _period7To13Dec, 'MKN-001', 'Honda Supra X 125 · BA 1920 MN', 'Overhaul Karburator & Rantai', 245000),
    _seed('TRX-034', DateTime(2026, 12, 13, 10, 0), _period7To13Dec, 'MKN-002', 'Yamaha Vixion · BA 4012 OP', 'Perbaikan Kopling & Tune Up', 325000),
    _seed('TRX-035', DateTime(2026, 12, 13, 13, 30), _period7To13Dec, 'MKN-003', 'Honda CB150R · BA 9023 QR', 'Perbaikan Spul & Kiprok', 215000),

    // ---- 13 – 19 Desember 2026 (periode berjalan) ----
    _seed('TRX-036', DateTime(2026, 12, 13, 15, 30), _period13To19Dec, 'MKN-001', 'Honda Vario 125 · BA 2231 KA', 'Servis Rem & Ganti Kampas', 105000),
    _seed('TRX-037', DateTime(2026, 12, 14, 10, 50), _period13To19Dec, 'MKN-007', 'Yamaha Byson · BA 6729 NP', 'Servis Rantai & Gir', 140000),
    _seed('TRX-038', DateTime(2026, 12, 15, 9, 10), _period13To19Dec, 'MKN-002', 'Honda Verza · BA 3158 QR', 'Tune Up & Servis Injeksi', 145000),
    _seed('TRX-039', DateTime(2026, 12, 15, 13, 45), _period13To19Dec, 'MKN-003', 'Yamaha Mio J · BA 9410 ST', 'Servis Kelistrikan & Cek Aki', 120000),
    _seed('TRX-040', DateTime(2026, 12, 16, 8, 55), _period13To19Dec, 'MKN-001', 'Honda PCX 160 · BA 6112 CD', 'Ganti Oli & Servis CVT', 130000),
    _seed('TRX-041', DateTime(2026, 12, 17, 11, 30), _period13To19Dec, 'MKN-006', 'Honda Beat · BA 5517 DC', 'Ganti Oli & Cek Rem', 80000),
    _seed('TRX-042', DateTime(2026, 12, 17, 15, 0), _period13To19Dec, 'MKN-001', 'Yamaha NMAX 155 · BA 8812 RT', 'Perbaikan Mesin Ringan', 230000),
    _seed('TRX-043', DateTime(2026, 12, 18, 10, 15), _period13To19Dec, 'MKN-002', 'Suzuki Address · BA 2085 UV', 'Ganti Oli & Servis CVT', 95000),
    _seed('TRX-044', DateTime(2026, 12, 19, 9, 20), _period13To19Dec, 'MKN-006', 'Honda Supra X 125 · BA 1920 MN', 'Servis Rutin & Ganti Busi', 90000),
    _seed('TRX-045', DateTime(2026, 12, 19, 14, 40), _period13To19Dec, 'MKN-001', 'Honda Genio · BA 3816 WX', 'Tune Up & Ganti V-Belt', 165000),
    _seed('TRX-046', DateTime(2026, 12, 19, 16, 10), _period13To19Dec, 'MKN-003', 'Yamaha Aerox 155 · BA 2910 AB', 'Perbaikan Spul & Kiprok', 190000),
  ];

  static final Set<String> _seedIds = _seedTransactions.map((t) => t.id).toSet();

  /// Semua transaksi (seed + Firestore + input sesi ini), terbaru di atas.
  final List<ServiceTransaction> _transactions = [];

  /// Input Admin pada sesi ini, dipertahankan walau sinkronisasi cloud gagal.
  final Map<String, ServiceTransaction> _localTransactions = {};

  /// ID transaksi yang dihapus Admin agar tidak muncul kembali saat sync cloud.
  final Set<String> _deletedTransactionIds = {};

  /// Periode yang gajinya sudah dihitung & disimpan (minggu lalu = lunas).
  final Set<String> _savedPayrollPeriods = {
    for (final p in seedPeriods)
      if (p != _period13To19Dec) p.label,
  };

  bool _seedChecked = false;

  List<Mechanic> get mechanics => List.unmodifiable(_mechanics);
  List<ServiceTransaction> get transactions => List.unmodifiable(_transactions);

  bool isPayrollSaved(String period) => _savedPayrollPeriods.contains(period);

  Mechanic? findMechanicById(String id) {
    for (final m in _mechanics) {
      if (m.id == id) return m;
    }
    return null;
  }

  ServiceTransaction? findTransactionById(String id) {
    for (final t in _transactions) {
      if (t.id == id) return t;
    }
    return null;
  }

  Mechanic? findMechanicByUsername(String username) {
    final clean = username.trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final m in _mechanics) {
      if (m.username.trim().toLowerCase() == clean) return m;
    }
    return null;
  }

  bool isUsernameTaken(String username, {String? excludeMechanicId}) {
    final clean = username.trim().toLowerCase();
    if (clean.isEmpty) return false;
    for (final acc in AuthService.staffAccounts) {
      if (acc.username.toLowerCase() == clean) return true;
    }
    for (final m in _mechanics) {
      if (excludeMechanicId != null && m.id == excludeMechanicId) continue;
      if (m.username.trim().toLowerCase() == clean) return true;
    }
    return false;
  }

  List<ServiceTransaction> transactionsInPeriod(String period) {
    return _transactions.where((t) => t.period == period).toList();
  }

  /// Transaksi milik mekanik; jika [period] diisi, hanya periode tersebut.
  List<ServiceTransaction> transactionsByMechanic(
    String mechanicId, {
    String? period,
  }) {
    return _transactions
        .where(
          (t) =>
              t.mechanicId == mechanicId &&
              (period == null || t.period == period),
        )
        .toList();
  }

  int totalFeeByMechanic(String mechanicId, {String? period}) {
    return transactionsByMechanic(
      mechanicId,
      period: period,
    ).fold(0, (total, item) => total + item.fee);
  }

  int totalFeeInPeriod(String period) {
    return transactionsInPeriod(
      period,
    ).fold(0, (total, item) => total + item.fee);
  }

  int totalMechanicShareInPeriod(String period) {
    return (totalFeeInPeriod(period) * 0.8).round();
  }

  int totalWorkshopShareInPeriod(String period) {
    return totalFeeInPeriod(period) - totalMechanicShareInPeriod(period);
  }

  /// Mekanik yang memiliki transaksi pada [period].
  List<Mechanic> mechanicsWithJobsIn(String period) {
    return _mechanics
        .where((m) => totalFeeByMechanic(m.id, period: period) > 0)
        .toList();
  }

  /// Arsip slip gaji mingguan seorang mekanik (terbaru di urutan pertama).
  List<WeeklyArchive> archivesForMechanic(String mechanicId) {
    return [
      for (final p in payPeriods)
        WeeklyArchive(
          payPeriod: p,
          serviceCount: transactionsByMechanic(
            mechanicId,
            period: p.label,
          ).length,
          totalFee: totalFeeByMechanic(mechanicId, period: p.label),
          isPaid: isPayrollSaved(p.label),
        ),
    ];
  }

  // --------------------------------------------------------------------------
  // Sinkronisasi Firestore
  // --------------------------------------------------------------------------

  void _initFirestoreSync() {
    try {
      FirebaseFirestore.instance
          .collection(_collection)
          .snapshots()
          .listen(
            _applyRemoteSnapshot,
            onError: (Object e) => debugPrint('Firestore sync note: $e'),
          );
      FirebaseFirestore.instance
          .collection(_mechanicsCollection)
          .snapshots()
          .listen(
            _applyRemoteMechanicsSnapshot,
            onError: (Object e) =>
                debugPrint('Firestore mechanics sync note: $e'),
          );
    } catch (e) {
      debugPrint('Firestore listener note: $e');
    }
  }

  void _applyRemoteMechanicsSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final remote = <String, Mechanic>{};
    for (final doc in snapshot.docs) {
      final mek = Mechanic.fromFirestore(doc.id, doc.data());
      if (mek != null) remote[mek.id] = mek;
    }

    if (!_mechanicsSeedChecked) {
      _mechanicsSeedChecked = true;
      _pushMissingSeedMechanics(remote.keys.toSet());
    }

    final merged = <String, Mechanic>{
      for (final m in _seedMechanics)
        if (!_deletedMechanicIds.contains(m.id)) m.id: m,
      for (final entry in remote.entries)
        if (!_deletedMechanicIds.contains(entry.key)) entry.key: entry.value,
      ..._localMechanics,
    };

    final sorted = merged.values.toList()
      ..sort((a, b) => _mechanicNumber(b.id).compareTo(_mechanicNumber(a.id)));
    // Pertahankan urutan seed (MKN-001..007) di bawah, mekanik baru di atas.
    final seedIds = _seedMechanics.map((m) => m.id).toSet();
    final newlyAdded = sorted.where((m) => !seedIds.contains(m.id)).toList();
    final seeded = sorted.where((m) => seedIds.contains(m.id)).toList()
      ..sort((a, b) => _mechanicNumber(a.id).compareTo(_mechanicNumber(b.id)));

    _mechanics
      ..clear()
      ..addAll(newlyAdded)
      ..addAll(seeded);
    notifyListeners();
  }

  void _pushMissingSeedMechanics(Set<String> remoteIds) {
    final missing = _seedMechanics
        .where(
          (m) =>
              !remoteIds.contains(m.id) &&
              !_deletedMechanicIds.contains(m.id),
        )
        .toList();
    if (missing.isEmpty) return;
    try {
      final collection = FirebaseFirestore.instance.collection(
        _mechanicsCollection,
      );
      final batch = FirebaseFirestore.instance.batch();
      for (final mek in missing) {
        batch.set(collection.doc(mek.id), mek.toFirestore());
      }
      batch.commit().catchError(
        (Object e) => debugPrint('Auto-seed mechanics note: $e'),
      );
    } catch (e) {
      debugPrint('Auto-seed mechanics note: $e');
    }
  }

  void _applyRemoteSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final remote = <String, ServiceTransaction>{};
    for (final doc in snapshot.docs) {
      final trx = ServiceTransaction.fromFirestore(doc.id, doc.data());
      if (trx != null) remote[trx.id] = trx;
    }

    if (!_seedChecked) {
      _seedChecked = true;
      _pushMissingSeeds(remote.keys.toSet());
    }

    // Prioritas: seed < data cloud < perubahan lokal sesi ini (hapus selalu menang).
    final merged = <String, ServiceTransaction>{
      for (final t in _seedTransactions)
        if (!_deletedTransactionIds.contains(t.id)) t.id: t,
      for (final entry in remote.entries)
        if (!_deletedTransactionIds.contains(entry.key)) entry.key: entry.value,
      ..._localTransactions,
    };
    for (final trx in merged.values) {
      _ensurePeriodForTransaction(trx);
    }
    _transactions
      ..clear()
      ..addAll(merged.values);
    _sortTransactions();
    notifyListeners();
  }

  /// Mengunggah data dummy yang belum ada di Firestore (idempoten, ID tetap).
  void _pushMissingSeeds(Set<String> remoteIds) {
    final missing = _seedTransactions
        .where(
          (t) =>
              !remoteIds.contains(t.id) &&
              !_deletedTransactionIds.contains(t.id),
        )
        .toList();
    if (missing.isEmpty) return;
    try {
      final collection = FirebaseFirestore.instance.collection(_collection);
      final batch = FirebaseFirestore.instance.batch();
      for (final trx in missing) {
        batch.set(collection.doc(trx.id), trx.toFirestore());
      }
      batch.commit().catchError(
        (Object e) => debugPrint('Auto-seed note: $e'),
      );
    } catch (e) {
      debugPrint('Auto-seed note: $e');
    }
  }

  void _sortTransactions() {
    _transactions.sort((a, b) {
      final periodCmp = periodIndex(a.period).compareTo(periodIndex(b.period));
      if (periodCmp != 0) return periodCmp;
      final isSeedA = _seedIds.contains(a.id);
      final isSeedB = _seedIds.contains(b.id);
      if (isSeedA != isSeedB) return isSeedA ? 1 : -1;
      final timeCmp = b.serviceAt.compareTo(a.serviceAt);
      if (timeCmp != 0) return timeCmp;
      return b.id.compareTo(a.id);
    });
  }

  static int _transactionNumber(String id) {
    if (!id.startsWith('TRX-')) return 0;
    return int.tryParse(id.substring(4)) ?? 0;
  }

  String _nextTransactionId() {
    var maxNumber = 0;
    for (final t in _transactions) {
      final number = _transactionNumber(t.id);
      if (number > maxNumber) maxNumber = number;
    }
    for (final id in _deletedTransactionIds) {
      final number = _transactionNumber(id);
      if (number > maxNumber) maxNumber = number;
    }
    for (final id in _seedIds) {
      final number = _transactionNumber(id);
      if (number > maxNumber) maxNumber = number;
    }
    return 'TRX-${(maxNumber + 1).toString().padLeft(3, '0')}';
  }

  // --------------------------------------------------------------------------
  // CRUD Mekanik (khusus Role Admin)
  // --------------------------------------------------------------------------

  static int _mechanicNumber(String id) {
    if (!id.startsWith('MKN-')) return 0;
    return int.tryParse(id.substring(4)) ?? 0;
  }

  String _nextMechanicId() {
    var maxNumber = 0;
    for (final m in _mechanics) {
      final number = _mechanicNumber(m.id);
      if (number > maxNumber) maxNumber = number;
    }
    for (final id in _deletedMechanicIds) {
      final number = _mechanicNumber(id);
      if (number > maxNumber) maxNumber = number;
    }
    return 'MKN-${(maxNumber + 1).toString().padLeft(3, '0')}';
  }

  Mechanic addMechanic({
    required String name,
    required String phone,
    required String specialty,
    required String username,
    String password = '123456',
    required bool isActive,
  }) {
    final cleanUsername = username.trim().toLowerCase();
    final cleanPassword = password.trim().isEmpty ? '123456' : password.trim();
    final created = Mechanic(
      id: _nextMechanicId(),
      name: name.trim(),
      phone: phone.trim(),
      specialty: specialty.trim(),
      username: cleanUsername,
      password: cleanPassword,
      isActive: isActive,
    );
    _deletedMechanicIds.remove(created.id);
    _localMechanics[created.id] = created;
    _mechanics.insert(0, created);
    notifyListeners();

    try {
      FirebaseFirestore.instance
          .collection(_mechanicsCollection)
          .doc(created.id)
          .set(created.toFirestore())
          .catchError(
            (Object e) => debugPrint('Firestore mechanic write note: $e'),
          );
    } catch (e) {
      debugPrint('Firestore mechanic write note: $e');
    }
    return created;
  }

  void updateMechanic(Mechanic updated) {
    final normalized = updated.copyWith(
      name: updated.name.trim(),
      phone: updated.phone.trim(),
      specialty: updated.specialty.trim(),
      username: updated.username.trim().toLowerCase(),
      password: updated.password.trim().isEmpty
          ? '123456'
          : updated.password.trim(),
    );
    final index = _mechanics.indexWhere((m) => m.id == normalized.id);
    if (index != -1) {
      _mechanics[index] = normalized;
      _localMechanics[normalized.id] = normalized;
      notifyListeners();

      try {
        FirebaseFirestore.instance
            .collection(_mechanicsCollection)
            .doc(normalized.id)
            .set(normalized.toFirestore())
            .catchError(
              (Object e) => debugPrint('Firestore mechanic update note: $e'),
            );
      } catch (e) {
        debugPrint('Firestore mechanic update note: $e');
      }
    }
  }

  void deleteMechanic(String id) {
    _mechanics.removeWhere((m) => m.id == id);
    _localMechanics.remove(id);
    _deletedMechanicIds.add(id);
    notifyListeners();

    try {
      FirebaseFirestore.instance
          .collection(_mechanicsCollection)
          .doc(id)
          .delete()
          .catchError(
            (Object e) => debugPrint('Firestore mechanic delete note: $e'),
          );
    } catch (e) {
      debugPrint('Firestore mechanic delete note: $e');
    }
  }

  // --------------------------------------------------------------------------
  // CRUD Transaksi Jasa Motor (khusus Role Admin)
  // --------------------------------------------------------------------------

  void _validateTransactionInput({
    required String mechanicId,
    required String serviceType,
    required int fee,
    required String motorcycleInfo,
  }) {
    final cleanMechanicId = mechanicId.trim();
    if (cleanMechanicId.isEmpty || findMechanicById(cleanMechanicId) == null) {
      throw ArgumentError('Mekanik tidak ditemukan: $mechanicId');
    }
    if (serviceType.trim().isEmpty) {
      throw ArgumentError('Jenis jasa servis tidak boleh kosong.');
    }
    if (motorcycleInfo.trim().isEmpty) {
      throw ArgumentError('Keterangan sepeda motor tidak boleh kosong.');
    }
    if (fee <= 0) {
      throw ArgumentError('Biaya jasa harus lebih dari Rp 0.');
    }
  }

  /// Mencatat transaksi sesuai waktu input ([serviceAt], default sekarang).
  /// Jika waktu input telah melewati periode mingguan sebelumnya, periode baru
  /// otomatis ditambahkan dan transaksi masuk ke periode tersebut.
  ServiceTransaction addTransaction({
    required String mechanicId,
    required String serviceType,
    required int fee,
    required String motorcycleInfo,
    DateTime? serviceAt,
  }) {
    _validateTransactionInput(
      mechanicId: mechanicId,
      serviceType: serviceType,
      fee: fee,
      motorcycleInfo: motorcycleInfo,
    );
    final recordedAt = serviceAt ?? DateTime.now();
    final targetPeriod = _ensurePeriodForDate(recordedAt);
    final trx = ServiceTransaction(
      id: _nextTransactionId(),
      serviceAt: recordedAt,
      period: targetPeriod.label,
      mechanicId: mechanicId.trim(),
      motorcycleInfo: motorcycleInfo.trim(),
      serviceType: serviceType.trim(),
      fee: fee,
    );
    _deletedTransactionIds.remove(trx.id);
    _localTransactions[trx.id] = trx;
    _transactions.add(trx);
    _sortTransactions();
    // Ada transaksi baru → gaji periode tujuan perlu dihitung ulang.
    _savedPayrollPeriods.remove(trx.period);
    notifyListeners();

    try {
      FirebaseFirestore.instance
          .collection(_collection)
          .doc(trx.id)
          .set(trx.toFirestore())
          .catchError((Object e) => debugPrint('Firestore write note: $e'));
    } catch (e) {
      debugPrint('Firestore write note: $e');
    }
    return trx;
  }

  /// Memperbarui data transaksi jasa yang sudah tercatat.
  ServiceTransaction updateTransaction({
    required String id,
    required String mechanicId,
    required String serviceType,
    required int fee,
    required String motorcycleInfo,
    DateTime? serviceAt,
  }) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw StateError('Transaksi tidak ditemukan: $id');
    }
    _validateTransactionInput(
      mechanicId: mechanicId,
      serviceType: serviceType,
      fee: fee,
      motorcycleInfo: motorcycleInfo,
    );

    final existing = _transactions[index];
    final effectiveTime = serviceAt ?? existing.serviceAt;
    final targetPeriod = serviceAt != null
        ? _ensurePeriodForDate(effectiveTime).label
        : existing.period;
    final updated = existing.copyWith(
      serviceAt: effectiveTime,
      period: targetPeriod,
      mechanicId: mechanicId.trim(),
      serviceType: serviceType.trim(),
      motorcycleInfo: motorcycleInfo.trim(),
      fee: fee,
    );

    _deletedTransactionIds.remove(updated.id);
    _transactions[index] = updated;
    _localTransactions[updated.id] = updated;
    _sortTransactions();
    _savedPayrollPeriods.remove(existing.period);
    _savedPayrollPeriods.remove(updated.period);
    notifyListeners();

    try {
      FirebaseFirestore.instance
          .collection(_collection)
          .doc(updated.id)
          .set(updated.toFirestore())
          .catchError((Object e) => debugPrint('Firestore update note: $e'));
    } catch (e) {
      debugPrint('Firestore update note: $e');
    }
    return updated;
  }

  /// Menghapus transaksi jasa dari daftar lokal dan Firestore (khusus Admin).
  ServiceTransaction? deleteTransaction(String id) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return null;
    final removed = _transactions.removeAt(index);
    _localTransactions.remove(id);
    _deletedTransactionIds.add(id);
    // Transaksi dihapus → gaji periode terkait perlu dihitung ulang.
    _savedPayrollPeriods.remove(removed.period);
    notifyListeners();

    try {
      FirebaseFirestore.instance
          .collection(_collection)
          .doc(id)
          .delete()
          .catchError((Object e) => debugPrint('Firestore delete note: $e'));
    } catch (e) {
      debugPrint('Firestore delete note: $e');
    }
    return removed;
  }

  void markPayrollSaved(String period) {
    if (_savedPayrollPeriods.add(period)) notifyListeners();
  }
}

/// Label jam transaksi yang otomatis berganti dari "Baru saja" ke jam input
/// asli tepat setelah 1 menit, tanpa perlu interaksi pengguna.
class TransactionTimeText extends StatefulWidget {
  final ServiceTransaction transaction;
  final TextStyle? style;
  final DateTime Function() nowProvider;

  const TransactionTimeText({
    super.key,
    required this.transaction,
    this.style,
    this.nowProvider = DateTime.now,
  });

  @override
  State<TransactionTimeText> createState() => _TransactionTimeTextState();
}

class _TransactionTimeTextState extends State<TransactionTimeText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  @override
  void didUpdateWidget(covariant TransactionTimeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transaction.id != widget.transaction.id ||
        oldWidget.transaction.serviceAt != widget.transaction.serviceAt ||
        oldWidget.nowProvider != widget.nowProvider) {
      _scheduleRefresh();
    }
  }

  void _scheduleRefresh() {
    _timer?.cancel();
    _timer = null;
    final remaining = widget.transaction.freshRemaining(widget.nowProvider());
    if (remaining == null) return;
    _timer = Timer(remaining + const Duration(milliseconds: 50), () {
      if (!mounted) return;
      setState(() {});
      _scheduleRefresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      widget.transaction.timeLabelAt(widget.nowProvider()),
      style: widget.style,
    );
  }
}

// Helper format Rupiah sederhana tanpa paket intl eksternal
String formatRupiah(int amount) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final reverseIndex = digits.length - i;
    buffer.write(digits[i]);
    if (reverseIndex > 1 && reverseIndex % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${isNegative ? '- ' : ''}Rp $buffer';
}

// ============================================================================
// ROOT WIDGET APLIKASI
// ============================================================================

class GajiinApp extends StatefulWidget {
  const GajiinApp({super.key});

  @override
  State<GajiinApp> createState() => _GajiinAppState();
}

class _GajiinAppState extends State<GajiinApp> {
  final GajiinStore _store = GajiinStore();
  UserAccount? _activeAccount;

  void _handleLogin(UserAccount account) {
    setState(() => _activeAccount = account);
  }

  void _handleLogout() {
    setState(() => _activeAccount = null);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gajiin — Bengkel Gudang Motor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.warmPaper,
        fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.orange,
          surface: AppColors.surface,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.carbon,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    final account = _activeAccount;
    switch (account?.role) {
      case UserRole.mekanik:
        return MekanikShell(
          store: _store,
          mechanicId: account!.mechanicId ?? 'MKN-001',
          onLogout: _handleLogout,
        );
      case UserRole.admin:
        return AdminShell(store: _store, onLogout: _handleLogout);
      case UserRole.owner:
        return OwnerShell(store: _store, onLogout: _handleLogout);
      case null:
        return LoginScreen(store: _store, onLoginSuccess: _handleLogin);
    }
  }
}

// ============================================================================
// KOMPONEN UI BERSAMA (Logo Gajiin, Header, Progress Bar 80:20)
// ============================================================================

class GajiinLogoMark extends StatelessWidget {
  final double size;
  const GajiinLogoMark({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.orange,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: Color(0x40F05A19),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        Icons.build_rounded,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }
}

class RoleHeader extends StatelessWidget {
  final String kicker;
  final String title;
  final UserRole role;
  final VoidCallback onLogout;
  final bool showBack;

  const RoleHeader({
    super.key,
    required this.kicker,
    required this.title,
    required this.role,
    required this.onLogout,
    this.showBack = false,
  });

  @override
  Widget build(BuildContext context) {
    final badgeBg = role == UserRole.owner
        ? AppColors.orangeDeep
        : AppColors.orange;
    final badgeFg = role == UserRole.admin ? AppColors.carbon : Colors.white;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.carbonTop, AppColors.carbonBottom],
        ),
        border: Border(left: BorderSide(color: AppColors.orange, width: 4)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showBack)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    icon: const Icon(
                      Icons.chevron_left,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const GajiinLogoMark(size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            kicker,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: Color(0xFFA39B8B),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  role.shortBadge,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: badgeFg,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Keluar / Ganti Role',
                onPressed: onLogout,
                icon: const Icon(
                  Icons.logout_rounded,
                  color: Color(0xFFA39B8B),
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SplitRatioBar extends StatelessWidget {
  final bool darkBackground;
  const SplitRatioBar({super.key, this.darkBackground = false});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Row(
        children: [
          Expanded(
            flex: 80,
            child: Container(height: 8, color: AppColors.orange),
          ),
          const SizedBox(width: 2),
          Expanded(
            flex: 20,
            child: Container(
              height: 8,
              color: darkBackground
                  ? AppColors.textSecondary
                  : AppColors.carbon,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SERVIS AUTENTIKASI (Pencocokan Username & Password ke UserRole)
// ============================================================================

class UserAccount {
  final String username;
  final String password;
  final UserRole role;
  final String name;
  final String? mechanicId;

  const UserAccount({
    required this.username,
    required this.password,
    required this.role,
    required this.name,
    this.mechanicId,
  });
}

class AuthService {
  static const List<UserAccount> staffAccounts = [
    UserAccount(
      username: 'admin.gudangmotor',
      password: '123456',
      role: UserRole.admin,
      name: 'Admin Gudang Motor',
    ),
    UserAccount(
      username: 'owner.bakhtiar',
      password: '123456',
      role: UserRole.owner,
      name: 'Bakhtiar (Owner)',
    ),
  ];

  static UserAccount? authenticate(
    String username,
    String password, {
    List<Mechanic> mechanics = const [],
  }) {
    final cleanUser = username.trim().toLowerCase();
    final cleanPass = password.trim();

    for (final acc in staffAccounts) {
      if (acc.username.toLowerCase() == cleanUser &&
          acc.password == cleanPass) {
        return acc;
      }
    }

    for (final mechanic in mechanics) {
      if (mechanic.username.trim().toLowerCase() == cleanUser &&
          mechanic.password == cleanPass) {
        return UserAccount(
          username: mechanic.username,
          password: mechanic.password,
          role: UserRole.mekanik,
          name: mechanic.name,
          mechanicId: mechanic.id,
        );
      }
    }
    return null;
  }
}

// ============================================================================
// FITUR 1: LOGIN & AUTENTIKASI BERBASIS USERNAME & PASSWORD
// ============================================================================

class LoginScreen extends StatefulWidget {
  final GajiinStore store;
  final ValueChanged<UserAccount> onLoginSuccess;

  const LoginScreen({
    super.key,
    required this.store,
    required this.onLoginSuccess,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  bool _rememberMe = true;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  void _submitLogin() {
    final username = _userController.text.trim();
    final password = _passController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = 'Username dan password wajib diisi.';
      });
      return;
    }

    final account = AuthService.authenticate(
      username,
      password,
      mechanics: widget.store.mechanics,
    );
    if (account == null) {
      setState(() {
        _errorMessage =
            'Username atau password salah. Periksa kembali akun Anda.';
      });
      return;
    }

    setState(() => _errorMessage = null);
    widget.onLoginSuccess(account);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.warmPaper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Logo & Branding
                Center(
                  child: Column(
                    children: [
                      const GajiinLogoMark(size: 56),
                      const SizedBox(height: 14),
                      const Text(
                        'GAJIIN',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Bengkel Gudang Motor · Padang',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Card Form Container
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x08000000),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Selamat Datang',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Masukkan akun Anda untuk melanjutkan',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.orangeSoft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Color(0x4DF05A19),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: AppColors.orangeText,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.orangeText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),

                      // Input Username
                      _buildInputLabel('Username'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _userController,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        decoration: _inputDecoration(
                          hint: 'Masukkan username Anda',
                          prefixIcon: Icons.person_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Input Password
                      _buildInputLabel('Password'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _passController,
                        obscureText: _obscurePassword,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        decoration: _inputDecoration(
                          hint: 'Masukkan password Anda',
                          prefixIcon: Icons.lock_outline_rounded,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: AppColors.textMuted,
                              size: 20,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Remember Me & Forgot Password
                      Row(
                        children: [
                          SizedBox(
                            height: 24,
                            width: 24,
                            child: Checkbox(
                              value: _rememberMe,
                              activeColor: AppColors.orange,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              onChanged: (v) =>
                                  setState(() => _rememberMe = v ?? true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Ingat saya',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () {},
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Lupa password?',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.orangeText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Tombol Masuk
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _submitLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.orange,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Masuk',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Footer Text
                const Center(
                  child: Text(
                    'Bengkel Gudang Motor Padang · Sistem Penggajian',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 14,
        color: AppColors.textMuted,
      ),
      prefixIcon: Icon(prefixIcon, color: AppColors.textMuted, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.warmPaper,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.orange, width: 1.5),
      ),
    );
  }
}

// ============================================================================
// ROLE 1: MEKANIK (Slip Gaji Mingguan & Riwayat Pekerjaan Akun Sendiri)
// ============================================================================

class MekanikShell extends StatefulWidget {
  final GajiinStore store;
  final String mechanicId;
  final VoidCallback onLogout;

  const MekanikShell({
    super.key,
    required this.store,
    required this.mechanicId,
    required this.onLogout,
  });

  @override
  State<MekanikShell> createState() => _MekanikShellState();
}

class _MekanikShellState extends State<MekanikShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final mechanic = widget.store.findMechanicById(widget.mechanicId);
        if (mechanic == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Data akun mekanik tidak ditemukan.',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: widget.onLogout,
                      child: const Text('Kembali ke Login'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final myJobs = widget.store.transactionsByMechanic(mechanic.id);

        return Scaffold(
          body: Column(
            children: [
              RoleHeader(
                kicker: _tabIndex == 0
                    ? 'GAJIIN · ROLE 1 MEKANIK'
                    : 'GAJIIN · RIWAYAT PEKERJAAN',
                title: _tabIndex == 0 ? 'Arsip Slip Gaji' : 'Riwayat Kerja',
                role: UserRole.mekanik,
                onLogout: widget.onLogout,
              ),
              Expanded(
                child: _tabIndex == 0
                    ? _MekanikSlipArchiveTab(
                        mechanic: mechanic,
                        archives: widget.store.archivesForMechanic(mechanic.id),
                        onOpenHistory: () => setState(() => _tabIndex = 1),
                      )
                    : _MekanikHistoryTab(mechanic: mechanic, jobs: myJobs),
              ),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _tabIndex,
            onTap: (index) => setState(() => _tabIndex = index),
            backgroundColor: AppColors.surface,
            selectedItemColor: AppColors.orange,
            unselectedItemColor: AppColors.textMuted,
            selectedLabelStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.description_outlined),
                activeIcon: Icon(Icons.description_rounded),
                label: 'Slip Gaji',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.history_rounded),
                label: 'Riwayat Pekerjaan',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MekanikSlipArchiveTab extends StatefulWidget {
  final Mechanic mechanic;

  /// Arsip seluruh periode (periode berjalan di urutan pertama).
  final List<WeeklyArchive> archives;
  final VoidCallback onOpenHistory;

  const _MekanikSlipArchiveTab({
    required this.mechanic,
    required this.archives,
    required this.onOpenHistory,
  });

  @override
  State<_MekanikSlipArchiveTab> createState() => _MekanikSlipArchiveTabState();
}

class _MekanikSlipArchiveTabState extends State<_MekanikSlipArchiveTab> {
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.archives.first.period;
  }

  @override
  Widget build(BuildContext context) {
    final allPeriods = widget.archives;
    final latestArchive = allPeriods.first;
    final currentLabel = latestArchive.period;
    final selectedArchive = allPeriods.firstWhere(
      (a) => a.period == _selectedPeriod,
      orElse: () => latestArchive,
    );

    // Pendapatan bulan ini = semua periode yang tanggal gajiannya jatuh
    // pada bulan yang sama dengan periode berjalan.
    final monthRef = latestArchive.payPeriod.end;
    final monthArchives = allPeriods.where(
      (a) =>
          a.payPeriod.end.year == monthRef.year &&
          a.payPeriod.end.month == monthRef.month,
    );
    final monthlyTotal = monthArchives.fold(
      0,
      (total, a) => total + a.mechanicShare,
    );
    final monthlyCount = monthArchives.fold(
      0,
      (total, a) => total + a.serviceCount,
    );
    final monthLabel =
        '${kMonthNamesId[monthRef.month - 1].toUpperCase()} ${monthRef.year}';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Kartu ringkasan pendapatan bulan ini
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [AppColors.orange, AppColors.orangeDark],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.mechanic.name.toUpperCase()} (${widget.mechanic.id}) · $monthLabel',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orangeSoft,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                formatRupiah(monthlyTotal),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'PENDAPATAN 80% BULAN INI · $monthlyCount SERVIS MOTOR',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orangeSoft,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Combobox Pemilihan Periode Mingguan
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PILIH PERIODE MINGGUAN',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey(selectedArchive.period),
                initialValue: selectedArchive.period,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceSoft,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
                items: allPeriods
                    .map((a) => DropdownMenuItem(value: a.period, child: Text(a.period)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedPeriod = v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        _buildPeriodCard(
          context,
          selectedArchive,
          isLatest: selectedArchive.period == currentLabel,
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.orangeSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Privasi Akun: Sistem otomatis hanya menampilkan slip gaji milik ${widget.mechanic.name}.',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.orangeDeep,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodCard(
    BuildContext context,
    WeeklyArchive archive, {
    required bool isLatest,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _MekanikSlipDetailPage(
              mechanic: widget.mechanic,
              archive: archive,
              onOpenHistory: () {
                Navigator.of(context).pop();
                widget.onOpenHistory();
              },
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isLatest ? AppColors.orange : AppColors.border,
            width: isLatest ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isLatest
                        ? (archive.isPaid
                            ? '● TERBARU · LUNAS'
                            : '● TERBARU · PROSES')
                        : 'LUNAS · ${archive.payDate.toUpperCase()}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isLatest
                          ? (archive.isPaid
                              ? AppColors.orangeText
                              : AppColors.textMuted)
                          : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    archive.period,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${archive.serviceCount} servis motor · Jasa ${formatRupiah(archive.totalFee)}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRupiah(archive.mechanicShare),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'BUKA SLIP →',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isLatest
                        ? AppColors.orangeText
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MekanikSlipDetailPage extends StatelessWidget {
  final Mechanic mechanic;
  final WeeklyArchive archive;
  final VoidCallback onOpenHistory;

  const _MekanikSlipDetailPage({
    required this.mechanic,
    required this.archive,
    required this.onOpenHistory,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          RoleHeader(
            kicker: 'GAJIIN · SLIP GAJI MINGGUAN',
            title: 'Slip Gaji Saya',
            role: UserRole.mekanik,
            showBack: true,
            onLogout: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Kartu identitas mekanik
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mechanic.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${mechanic.id} · ${mechanic.specialty.toUpperCase()}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            archive.period,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${archive.serviceCount} SERVIS MOTOR',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.orangeText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Kartu slip digital resmi
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'SLIP GAJI DIGITAL · GAJIIN',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'NO. 1226-${mechanic.id}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22, color: AppColors.divider),
                      _metaRow('BENGKEL', 'GUDANG MOTOR PADANG'),
                      const SizedBox(height: 6),
                      _metaRow('PERIODE', archive.period),
                      const SizedBox(height: 6),
                      _metaRow('DIBAYARKAN', archive.payDate),
                      const SizedBox(height: 14),
                      const Text(
                        'VISUALISASI BAGI HASIL (80% MEKANIK : 20% BENGKEL)',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const SplitRatioBar(),
                      const SizedBox(height: 16),
                      _amountRow(
                        'Total jasa servis motor (${archive.serviceCount} unit)',
                        formatRupiah(archive.totalFee),
                      ),
                      const SizedBox(height: 8),
                      _amountRow(
                        'Bagian bengkel (20%)',
                        formatRupiah(-archive.workshopShare),
                        muted: true,
                      ),
                      const SizedBox(height: 16),

                      // Sorotan gaji bersih diterima
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: const LinearGradient(
                            colors: [
                              AppColors.carbonTop,
                              AppColors.carbonBottom,
                            ],
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'GAJI BERSIH DITERIMA MEKANIK (80%)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFA39B8B),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formatRupiah(archive.mechanicShare),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            const Text(
                              '80%',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.orange,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.orangeSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'STATUS PEMBAYARAN',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.orangeDeep,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: archive.isPaid
                                    ? AppColors.orangeSoft
                                    : AppColors.surfaceSoft,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: archive.isPaid
                                      ? AppColors.orange
                                      : AppColors.border,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                archive.isPaid ? 'LUNAS' : 'BELUM DIBAYAR',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: archive.isPaid
                                      ? AppColors.orangeText
                                      : AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 28, color: AppColors.divider),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _signatureBlock('PENERIMA (MEKANIK)', mechanic.name),
                          _signatureBlock(
                            'ADMIN (STAFF GUDANG)',
                            'Ryan Munandar',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: onOpenHistory,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      foregroundColor: AppColors.carbon,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'LIHAT RIWAYAT →',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10,
            color: AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _amountRow(String label, String value, {bool muted = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: muted ? AppColors.textMuted : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _signatureBlock(String role, String name) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          role,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 9,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          name,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _MekanikHistoryTab extends StatelessWidget {
  final Mechanic mechanic;
  final List<ServiceTransaction> jobs;

  const _MekanikHistoryTab({required this.mechanic, required this.jobs});

  @override
  Widget build(BuildContext context) {
    final totalFee = jobs.fold(0, (total, item) => total + item.fee);
    final totalShare = (totalFee * 0.8).round();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [AppColors.orange, AppColors.orangeDark],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${jobs.length} SERVIS SEPEDA MOTOR · TOTAL JASA ${formatRupiah(totalFee)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orangeSoft,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Bagian Anda (80%): ${formatRupiah(totalShare)}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'RINCIAN SERVIS MOTOR (${mechanic.name.toUpperCase()})',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: jobs.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Belum ada riwayat transaksi servis motor untuk akun ini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: jobs.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final job = jobs[index];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: Text(
                        job.dateLabel,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.motorcycleInfo,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${job.serviceType} · Jasa ${formatRupiah(job.fee)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '+${formatRupiah(job.mechanicShare)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.orangeText,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// ROLE 2: ADMIN (Kelola Mekanik, Transaksi Jasa Motor, Hitung Gaji 80:20)
// ============================================================================

class AdminShell extends StatefulWidget {
  final GajiinStore store;
  final VoidCallback onLogout;

  const AdminShell({super.key, required this.store, required this.onLogout});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tabIndex = 0;

  String get _kicker {
    switch (_tabIndex) {
      case 0:
        return 'GAJIIN · ROLE 2 ADMIN';
      case 1:
        return 'GAJIIN · TRANSAKSI JASA MOTOR';
      default:
        return 'GAJIIN · HITUNG GAJI MINGGUAN';
    }
  }

  String get _title {
    switch (_tabIndex) {
      case 0:
        return 'Data Mekanik';
      case 1:
        return 'Transaksi Jasa';
      default:
        return 'Hitung Gaji 80:20';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        return Scaffold(
          body: Column(
            children: [
              RoleHeader(
                kicker: _kicker,
                title: _title,
                role: UserRole.admin,
                onLogout: widget.onLogout,
              ),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    _AdminMechanicsTab(store: widget.store),
                    _AdminTransactionsTab(store: widget.store),
                    _AdminPayrollTab(store: widget.store),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _tabIndex,
            onTap: (index) => setState(() => _tabIndex = index),
            backgroundColor: AppColors.surface,
            selectedItemColor: AppColors.orange,
            unselectedItemColor: AppColors.textMuted,
            selectedLabelStyle: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.person_outline_rounded),
                activeIcon: Icon(Icons.person_rounded),
                label: 'Mekanik',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.receipt_long_outlined),
                activeIcon: Icon(Icons.receipt_long_rounded),
                label: 'Transaksi',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.calculate_outlined),
                activeIcon: Icon(Icons.calculate_rounded),
                label: 'Hitung Gaji',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AdminMechanicsTab extends StatefulWidget {
  final GajiinStore store;
  const _AdminMechanicsTab({required this.store});

  @override
  State<_AdminMechanicsTab> createState() => _AdminMechanicsTabState();
}

class _AdminMechanicsTabState extends State<_AdminMechanicsTab> {
  String _query = '';

  void _openMechanicForm({Mechanic? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final specCtrl = TextEditingController(text: existing?.specialty ?? '');
    final userCtrl = TextEditingController(text: existing?.username ?? '');
    final passCtrl = TextEditingController(
      text: existing?.password ?? '123456',
    );
    bool isActive = existing?.isActive ?? true;
    String? validationError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.warmPaper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      existing == null
                          ? 'Tambah Mekanik Baru'
                          : 'Ubah Data Mekanik',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (validationError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.orangeSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.orange),
                        ),
                        child: Text(
                          validationError!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.orangeDeep,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    _modalField('Nama Lengkap Mekanik *', nameCtrl),
                    const SizedBox(height: 10),
                    _modalField('Nomor HP / WhatsApp *', phoneCtrl),
                    const SizedBox(height: 10),
                    _modalField('Keahlian Sepeda Motor *', specCtrl),
                    const SizedBox(height: 10),
                    _modalField(
                      'Username Login Mekanik *',
                      userCtrl,
                      hintText: 'Contoh: mekanik.rizki',
                    ),
                    const SizedBox(height: 10),
                    _modalField(
                      'Password Login Mekanik *',
                      passCtrl,
                      hintText: 'Default: 123456',
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Status Aktif Bekerja',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      activeThumbColor: AppColors.orange,
                      value: isActive,
                      onChanged: (v) => setModalState(() => isActive = v),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () {
                          final cleanName = nameCtrl.text.trim();
                          final cleanPhone = phoneCtrl.text.trim();
                          final cleanSpec = specCtrl.text.trim();
                          final cleanUser = userCtrl.text.trim().toLowerCase();
                          final cleanPass = passCtrl.text.trim();

                          if (cleanName.isEmpty || cleanPhone.isEmpty) {
                            setModalState(() {
                              validationError =
                                  'Nama lengkap dan nomor HP mekanik wajib diisi.';
                            });
                            return;
                          }
                          if (cleanUser.isEmpty) {
                            setModalState(() {
                              validationError =
                                  'Username login mekanik wajib diisi.';
                            });
                            return;
                          }
                          if (cleanPass.isEmpty) {
                            setModalState(() {
                              validationError =
                                  'Password login mekanik wajib diisi.';
                            });
                            return;
                          }
                          if (widget.store.isUsernameTaken(
                            cleanUser,
                            excludeMechanicId: existing?.id,
                          )) {
                            setModalState(() {
                              validationError =
                                  'Username "$cleanUser" sudah digunakan akun lain.';
                            });
                            return;
                          }

                          if (existing == null) {
                            final created = widget.store.addMechanic(
                              name: cleanName,
                              phone: cleanPhone,
                              specialty: cleanSpec.isEmpty
                                  ? 'Servis Sepeda Motor'
                                  : cleanSpec,
                              username: cleanUser,
                              password: cleanPass,
                              isActive: isActive,
                            );
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Mekanik ${created.name} ditambahkan (login: ${created.username})',
                                ),
                              ),
                            );
                          } else {
                            widget.store.updateMechanic(
                              existing.copyWith(
                                name: cleanName,
                                phone: cleanPhone,
                                specialty: cleanSpec.isEmpty
                                    ? existing.specialty
                                    : cleanSpec,
                                username: cleanUser,
                                password: cleanPass,
                                isActive: isActive,
                              ),
                            );
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Data mekanik $cleanName diperbarui.',
                                ),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange,
                          foregroundColor: AppColors.carbon,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'SIMPAN DATA MEKANIK',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (existing != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () {
                            widget.store.deleteMechanic(existing.id);
                            Navigator.of(ctx).pop();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.orangeDeep,
                            side: const BorderSide(color: AppColors.orange),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'HAPUS DATA MEKANIK INI',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _modalField(
    String label,
    TextEditingController ctrl, {
    String? hintText,
  }) {
    return TextField(
      controller: ctrl,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.store.mechanics;
    final activeCount = all.where((m) => m.isActive).length;
    final filtered = all.where((m) {
      final q = _query.toLowerCase();
      return m.name.toLowerCase().contains(q) || m.phone.contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Cari nama mekanik atau no. HP...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: AppColors.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.carbon),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              _statBox('TOTAL', '${all.length}', AppColors.textPrimary),
              _verticalLine(),
              _statBox('AKTIF', '$activeCount', AppColors.orange),
              _verticalLine(),
              _statBox(
                'CUTI',
                '${all.length - activeCount}',
                AppColors.textPrimary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'DAFTAR MEKANIK BENGKEL',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textMuted,
              ),
            ),
            Text(
              '${filtered.length} ORANG',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, index) {
                final m = filtered[index];
                return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.warmPaper,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    m.initials,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  m.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${m.phone} · ${m.specialty}\n@${m.username}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      m.isActive ? '● AKTIF' : '● CUTI',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: m.isActive
                            ? AppColors.orangeText
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'UBAH / HAPUS',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                onTap: () => _openMechanicForm(existing: m),
              );
            },
          ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: () => _openMechanicForm(),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'TAMBAH MEKANIK BARU',
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.carbon,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statBox(String label, String value, Color valueColor) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _verticalLine() =>
      Container(width: 1, height: 34, color: AppColors.divider);
}

class _AdminTransactionsTab extends StatefulWidget {
  final GajiinStore store;
  const _AdminTransactionsTab({required this.store});

  @override
  State<_AdminTransactionsTab> createState() => _AdminTransactionsTabState();
}

class _AdminTransactionsTabState extends State<_AdminTransactionsTab> {
  late String _selectedPeriod;

  static const _defaultServiceTypes = [
    'Ganti Oli & Servis CVT',
    'Tune Up & Servis Injeksi',
    'Servis Rem & Ganti Kampas',
    'Perbaikan Mesin Ringan',
    'Servis Kelistrikan & Cek Aki',
  ];

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.store.currentPeriod.label;
  }

  Future<void> _confirmDeleteTransaction(
    ServiceTransaction trx, {
    BuildContext? modalContext,
  }) async {
    final mekName =
        widget.store.findMechanicById(trx.mechanicId)?.name ?? trx.mechanicId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: AppColors.warmPaper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Hapus Transaksi?',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Transaksi ${trx.id} akan dihapus secara permanen dari periode ${trx.period}.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mekName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${trx.motorcycleInfo} · ${trx.serviceType}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(trx.fee),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.orangeDeep,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Total jasa & perhitungan gaji mekanik pada periode ini akan diperbarui otomatis.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text(
                'BATAL',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orangeDeep,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'HAPUS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    final removed = widget.store.deleteTransaction(trx.id);
    if (modalContext != null && modalContext.mounted) {
      Navigator.of(modalContext).pop();
    }
    if (removed != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Transaksi ${removed.id} (${formatRupiah(removed.fee)}) berhasil dihapus.',
          ),
        ),
      );
    }
  }

  void _openTransactionModal({ServiceTransaction? existing}) {
    final activeMechanics = widget.store.mechanics
        .where((m) => m.isActive)
        .toList();
    final selectableMechanics = <Mechanic>[...activeMechanics];
    if (existing != null) {
      final existingMechanic = widget.store.findMechanicById(
        existing.mechanicId,
      );
      if (existingMechanic != null &&
          selectableMechanics.every((m) => m.id != existingMechanic.id)) {
        selectableMechanics.insert(0, existingMechanic);
      }
    }
    if (selectableMechanics.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Belum ada mekanik aktif. Tambahkan mekanik terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    String selectedMechanicId =
        existing != null &&
            selectableMechanics.any((m) => m.id == existing.mechanicId)
        ? existing.mechanicId
        : selectableMechanics.first.id;

    final serviceTypes = <String>[..._defaultServiceTypes];
    if (existing != null && !serviceTypes.contains(existing.serviceType)) {
      serviceTypes.insert(0, existing.serviceType);
    }
    String selectedService = existing?.serviceType ?? serviceTypes.first;
    final feeCtrl = TextEditingController(
      text: existing != null ? existing.fee.toString() : '',
    );
    final motorCtrl = TextEditingController(
      text: existing?.motorcycleInfo ?? '',
    );
    String? validationError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.warmPaper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final parsedFee =
                int.tryParse(feeCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                0;
            final share80 = (parsedFee * 0.8).round();
            final share20 = parsedFee - share80;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      existing == null
                          ? 'Catat Jasa Sepeda Motor'
                          : 'Ubah Transaksi ${existing.id}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (validationError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.orangeSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.orange),
                        ),
                        child: Text(
                          validationError!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.orangeDeep,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedMechanicId,
                      decoration: InputDecoration(
                        labelText: 'Mekanik Pengerja *',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: selectableMechanics
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.id,
                              child: Text(
                                m.isActive
                                    ? '${m.name} (${m.id})'
                                    : '${m.name} (${m.id} · Nonaktif)',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() => selectedMechanicId = v);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedService,
                      decoration: InputDecoration(
                        labelText: 'Jenis Jasa Sepeda Motor *',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: serviceTypes
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedService = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: feeCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Biaya Jasa (Rp) *',
                        hintText: 'Contoh: 120000',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: motorCtrl,
                      decoration: InputDecoration(
                        labelText: 'Keterangan (Tipe Motor & Plat) *',
                        hintText: 'Contoh: Honda Vario 160 · BA 4521 QX',
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Simulasi otomatis bagi hasil 80:20
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.orangeSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SIMULASI BAGI HASIL OTOMATIS (80% : 20%)',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.orangeDeep,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const SplitRatioBar(),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Mekanik 80%: ${formatRupiah(share80)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Bengkel 20%: ${formatRupiah(share20)}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.orangeDeep,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () {
                          final cleanMotor = motorCtrl.text.trim();
                          // Validasi sesuai BPMN: tolak jika data belum lengkap / tidak valid
                          if (parsedFee <= 0 || cleanMotor.isEmpty) {
                            setModalState(() {
                              validationError =
                                  'Data belum lengkap! Isi biaya jasa (> 0) dan tipe sepeda motor.';
                            });
                            return;
                          }
                          if (widget.store.findMechanicById(
                                selectedMechanicId,
                              ) ==
                              null) {
                            setModalState(() {
                              validationError =
                                  'Mekanik terpilih tidak ditemukan. Pilih mekanik yang valid.';
                            });
                            return;
                          }

                          if (existing == null) {
                            final prevPeriodCount = widget.store.periods.length;
                            final added = widget.store.addTransaction(
                              mechanicId: selectedMechanicId,
                              serviceType: selectedService,
                              fee: parsedFee,
                              motorcycleInfo: cleanMotor,
                            );
                            final createdNewPeriod =
                                widget.store.periods.length > prevPeriodCount;
                            if (_selectedPeriod != added.period) {
                              setState(() {
                                _selectedPeriod = added.period;
                              });
                            }
                            Navigator.of(ctx).pop();
                            if (createdNewPeriod && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Periode baru "${added.period}" otomatis dibuat & transaksi tersimpan.',
                                  ),
                                ),
                              );
                            }
                          } else {
                            widget.store.updateTransaction(
                              id: existing.id,
                              mechanicId: selectedMechanicId,
                              serviceType: selectedService,
                              fee: parsedFee,
                              motorcycleInfo: cleanMotor,
                            );
                            Navigator.of(ctx).pop();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Transaksi ${existing.id} berhasil diperbarui.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange,
                          foregroundColor: AppColors.carbon,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          existing == null
                              ? 'SIMPAN TRANSAKSI JASA →'
                              : 'SIMPAN PERUBAHAN →',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (existing != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () => _confirmDeleteTransaction(
                            existing,
                            modalContext: ctx,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.orangeDeep,
                            side: const BorderSide(color: AppColors.orange),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'HAPUS TRANSAKSI INI',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedPayPeriod =
        widget.store.periodByLabel(_selectedPeriod) ??
        widget.store.currentPeriod;
    final activePeriodLabel = selectedPayPeriod.label;
    final trxList = widget.store.transactionsInPeriod(activePeriodLabel);
    final periodTotalFee = widget.store.totalFeeInPeriod(activePeriodLabel);
    final periodMechanicShare = widget.store.totalMechanicShareInPeriod(
      activePeriodLabel,
    );
    final periodWorkshopShare = widget.store.totalWorkshopShareInPeriod(
      activePeriodLabel,
    );

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PERIODE MINGGUAN',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey(activePeriodLabel),
                    initialValue: activePeriodLabel,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppColors.surfaceSoft,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    items: widget.store.periods
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedPeriod = v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  colors: [AppColors.orange, AppColors.orangeDark],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOTAL JASA MINGGUAN · ${selectedPayPeriod.shortLabel}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.orangeSoft,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    formatRupiah(periodTotalFee),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${trxList.length} SERVIS MOTOR · 80% ${formatRupiah(periodMechanicShare)} · 20% ${formatRupiah(periodWorkshopShare)}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.orangeSoft,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TRANSAKSI SERVIS SEPEDA MOTOR',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  '${trxList.length} SERVIS',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: trxList.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'Belum ada transaksi servis motor pada periode ini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: trxList.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.divider),
                      itemBuilder: (_, index) {
                        final t = trxList[index];
                        final mekName =
                            widget.store.findMechanicById(t.mechanicId)?.name ??
                            t.mechanicId;
                        return Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 68,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    TransactionTimeText(
                                      key: ValueKey(
                                        '${t.id}_${t.serviceAt.microsecondsSinceEpoch}',
                                      ),
                                      transaction: t,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      t.dateLabel,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Text(
                                      t.id,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 8.5,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mekName,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${t.motorcycleInfo} · ${t.serviceType}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '80% MEKANIK ${formatRupiah(t.mechanicShare)}',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.orangeText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatRupiah(t.fee),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        key: ValueKey('edit_trx_${t.id}'),
                                        onTap: () => _openTransactionModal(
                                          existing: t,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Tooltip(
                                          message: 'Ubah transaksi',
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: AppColors.surfaceSoft,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: AppColors.border,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.edit_outlined,
                                              size: 15,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        key: ValueKey('delete_trx_${t.id}'),
                                        onTap: () =>
                                            _confirmDeleteTransaction(t),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Tooltip(
                                          message: 'Hapus transaksi',
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: AppColors.orangeSoft,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: AppColors.orange,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 15,
                                              color: AppColors.orangeDeep,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton.extended(
            onPressed: () => _openTransactionModal(),
            backgroundColor: AppColors.orange,
            foregroundColor: AppColors.carbon,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Catat Jasa',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }
}

class _AdminPayrollTab extends StatefulWidget {
  final GajiinStore store;
  const _AdminPayrollTab({required this.store});

  @override
  State<_AdminPayrollTab> createState() => _AdminPayrollTabState();
}

class _AdminPayrollTabState extends State<_AdminPayrollTab> {
  final Set<String> _selectedIds = {};
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.store.periods.first;
    _selectedIds.addAll(
      widget.store.mechanicsWithJobsIn(_selectedPeriod).map((m) => m.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Hanya tampilkan mekanik yang memiliki transaksi pada periode terpilih
    final mechanicsWithJobs = widget.store.mechanicsWithJobsIn(_selectedPeriod);
    final selectedCount = mechanicsWithJobs
        .where((m) => _selectedIds.contains(m.id))
        .length;

    int totalSelectedFee = 0;
    for (final m in mechanicsWithJobs) {
      if (_selectedIds.contains(m.id)) {
        totalSelectedFee += widget.store.totalFeeByMechanic(
          m.id,
          period: _selectedPeriod,
        );
      }
    }
    final totalMechanicPay = (totalSelectedFee * 0.8).round();
    final totalWorkshopCut = totalSelectedFee - totalMechanicPay;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'PERIODE MINGGUAN',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMuted,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.orangeSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'BENGKEL GUDANG MOTOR',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: AppColors.orangeText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedPeriod,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceSoft,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
                items: widget.store.periods
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _selectedPeriod = v;
                      _selectedIds
                        ..clear()
                        ..addAll(
                          widget.store.mechanicsWithJobsIn(v).map((m) => m.id),
                        );
                    });
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [AppColors.orange, AppColors.orangeDark],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TOTAL GAJI MEKANIK (80%)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.orangeSoft,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.carbon,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.store.isPayrollSaved(_selectedPeriod)
                          ? 'TERSIMPAN'
                          : 'SIAP SIMPAN',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                formatRupiah(totalMechanicPay),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'TOTAL JASA ${formatRupiah(totalSelectedFee)} · BENGKEL (20%) ${formatRupiah(totalWorkshopCut)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orangeSoft,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'PILIH MEKANIK ($selectedCount / ${mechanicsWithJobs.length} DIPILIH)',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: mechanicsWithJobs.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, index) {
                final m = mechanicsWithJobs[index];
                final fee = widget.store.totalFeeByMechanic(
                  m.id,
                  period: _selectedPeriod,
                );
                final share80 = (fee * 0.8).round();
                final share20 = fee - share80;
                final checked = _selectedIds.contains(m.id);

                return CheckboxListTile(
                value: checked,
                activeColor: AppColors.carbon,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedIds.add(m.id);
                    } else {
                      _selectedIds.remove(m.id);
                    }
                  });
                },
                title: Text(
                  m.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Jasa ${formatRupiah(fee)} · Bengkel ${formatRupiah(share20)}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
                secondary: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupiah(share80),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      '80%',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.orangeText,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          ),
        ),
        const SizedBox(height: 16),
        const SplitRatioBar(),
        const SizedBox(height: 6),
        Text(
          '80% MEKANIK (${formatRupiah(totalMechanicPay)}) · 20% BENGKEL (${formatRupiah(totalWorkshopCut)})',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.orangeDeep,
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: selectedCount == 0
                ? null
                : () {
                    widget.store.markPayrollSaved(_selectedPeriod);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Gaji mingguan $_selectedPeriod (${formatRupiah(totalMechanicPay)}) tersimpan & diterbitkan ke slip mekanik.',
                        ),
                      ),
                    );
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange,
              foregroundColor: AppColors.carbon,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'HITUNG & SIMPAN GAJI MINGGUAN',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Icon(Icons.arrow_forward_rounded, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// ROLE 3: OWNER (Laporan Mingguan, Simpan PDF & Lihat Data Read-Only)
// ============================================================================

class OwnerShell extends StatefulWidget {
  final GajiinStore store;
  final VoidCallback onLogout;

  const OwnerShell({super.key, required this.store, required this.onLogout});

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _tabIndex = 0;

  String get _kicker {
    return _tabIndex == 0
        ? 'GAJIIN · ROLE 3 OWNER'
        : 'GAJIIN · LIHAT DATA (READ-ONLY)';
  }

  String get _title {
    switch (_tabIndex) {
      case 0:
        return 'Laporan Gaji';
      case 1:
        return 'Data Mekanik';
      default:
        return 'Transaksi Jasa';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        return Scaffold(
          body: Column(
            children: [
              RoleHeader(
                kicker: _kicker,
                title: _title,
                role: UserRole.owner,
                onLogout: widget.onLogout,
              ),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    _OwnerReportTab(store: widget.store),
                    _OwnerReadOnlyMechanicsTab(store: widget.store),
                    _OwnerReadOnlyTransactionsTab(store: widget.store),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _tabIndex,
            onTap: (index) => setState(() => _tabIndex = index),
            backgroundColor: AppColors.surface,
            selectedItemColor: AppColors.orange,
            unselectedItemColor: AppColors.textMuted,
            selectedLabelStyle: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.bar_chart_rounded),
                label: 'Laporan',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.person_outline_rounded),
                activeIcon: Icon(Icons.person_rounded),
                label: 'Mekanik',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.receipt_long_outlined),
                activeIcon: Icon(Icons.receipt_long_rounded),
                label: 'Transaksi',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OwnerReportTab extends StatefulWidget {
  final GajiinStore store;
  const _OwnerReportTab({required this.store});

  @override
  State<_OwnerReportTab> createState() => _OwnerReportTabState();
}

class _OwnerReportTabState extends State<_OwnerReportTab> {
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.store.currentPeriod.label;
  }

  @override
  Widget build(BuildContext context) {
    final periodTransactions = widget.store.transactionsInPeriod(
      _selectedPeriod,
    );
    final mechanicsWithJobs = widget.store.mechanicsWithJobsIn(_selectedPeriod);
    final periodTotalFee = widget.store.totalFeeInPeriod(_selectedPeriod);
    final periodMechanicShare = widget.store.totalMechanicShareInPeriod(
      _selectedPeriod,
    );
    final periodWorkshopShare = widget.store.totalWorkshopShareInPeriod(
      _selectedPeriod,
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PERIODE MINGGUAN',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedPeriod,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceSoft,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
                items: widget.store.periods
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedPeriod = v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'RINCIAN PER MEKANIK',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textMuted,
              ),
            ),
            Text(
              '${periodTransactions.length} SERVIS MOTOR',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: mechanicsWithJobs.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final m = mechanicsWithJobs[index];
              final jobs = widget.store.transactionsByMechanic(
                m.id,
                period: _selectedPeriod,
              );
              final fee = widget.store.totalFeeByMechanic(
                m.id,
                period: _selectedPeriod,
              );
              final share80 = (fee * 0.8).round();

              return ListTile(
                leading: Text(
                  '0${index + 1}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                  ),
                ),
                title: Text(
                  m.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${jobs.length} SERVIS MOTOR · JASA ${formatRupiah(fee)}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupiah(share80),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      '80%',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.orangeText,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // Kartu Ringkasan Gelap + Tombol Ekspor PDF
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [AppColors.carbonTop, AppColors.carbonBottom],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TOTAL GAJI MEKANIK (80%) · $_selectedPeriod',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFA39B8B),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatRupiah(periodMechanicShare),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              const SplitRatioBar(darkBackground: true),
              const SizedBox(height: 8),
              Text(
                'TOTAL JASA ${formatRupiah(periodTotalFee)} · BENGKEL (20%) ${formatRupiah(periodWorkshopShare)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orange,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _openPdfPreview(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: AppColors.carbon,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'SIMPAN PDF',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openPdfPreview(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _OwnerExportPreviewPage(
          store: widget.store,
          period: _selectedPeriod,
        ),
      ),
    );
  }
}

class _OwnerExportPreviewPage extends StatefulWidget {
  final GajiinStore store;
  final String period;

  const _OwnerExportPreviewPage({
    required this.store,
    required this.period,
  });

  @override
  State<_OwnerExportPreviewPage> createState() =>
      _OwnerExportPreviewPageState();
}

class _OwnerExportPreviewPageState extends State<_OwnerExportPreviewPage> {
  bool _isSaving = false;
  String? _savedFilePath;
  String? _errorMessage;

  Future<void> _savePdfToLocal() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final period = widget.period;
      final mechanicsWithJobs = widget.store.mechanicsWithJobsIn(period);
      final rows = mechanicsWithJobs.map((m) {
        final jobs = widget.store.transactionsByMechanic(m.id, period: period);
        final fee = widget.store.totalFeeByMechanic(m.id, period: period);
        final share80 = (fee * 0.8).round();
        return OwnerMechanicReportRow(
          mechanicId: m.id,
          mechanicName: m.name,
          serviceCount: jobs.length,
          totalFee: fee,
          mechanicShare: share80,
          workshopShare: fee - share80,
        );
      }).toList();

      final saved = await OwnerReportPdfService.saveReportToLocalFile(
        period: period,
        rows: rows,
        totalFee: widget.store.totalFeeInPeriod(period),
        totalMechanicShare: widget.store.totalMechanicShareInPeriod(period),
        totalWorkshopShare: widget.store.totalWorkshopShareInPeriod(period),
        totalServices: widget.store.transactionsInPeriod(period).length,
      );

      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _savedFilePath = saved.displayPath;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF tersimpan di ${saved.displayPath}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Gagal menyimpan PDF ke penyimpanan lokal: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menyimpan file PDF ke penyimpanan lokal.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = widget.period;
    final mechanicsWithJobs = widget.store.mechanicsWithJobsIn(period);
    final periodMechanicShare = widget.store.totalMechanicShareInPeriod(period);
    final periodWorkshopShare = widget.store.totalWorkshopShareInPeriod(period);

    return Scaffold(
      body: Column(
        children: [
          RoleHeader(
            kicker: 'GAJIIN · OUTPUT LAPORAN',
            title: 'Simpan PDF',
            role: UserRole.owner,
            showBack: true,
            onLogout: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'METODE OUTPUT LAPORAN',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.orange, width: 2),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Simpan PDF',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Arsip digital disimpan ke file lokal perangkat',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        '✓ DIPILIH',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.orangeText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'PRATINJAU DOKUMEN A4',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),

                // Pratinjau kop & tabel laporan A4 Bengkel Gudang Motor
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const GajiinLogoMark(size: 26),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'GAJIIN · BENGKEL GUDANG MOTOR',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'PADANG · JL. PROF. DR. HAMKA',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 8.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(height: 2, color: AppColors.orange),
                      const SizedBox(height: 10),
                      Text(
                        'LAPORAN GAJI MEKANIK MINGGUAN ($period)',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final m in mechanicsWithJobs) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                formatRupiah(
                                  widget.store.totalFeeByMechanic(
                                    m.id,
                                    period: period,
                                  ),
                                ),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                formatRupiah(
                                  (widget.store.totalFeeByMechanic(
                                            m.id,
                                            period: period,
                                          ) *
                                          0.8)
                                      .round(),
                                ),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.carbon,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TOTAL GAJI MEKANIK (80%)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 8.5,
                                    color: Color(0xFFA39B8B),
                                  ),
                                ),
                                Text(
                                  formatRupiah(periodMechanicShare),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'BENGKEL 20%: ${formatRupiah(periodWorkshopShare)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.orange,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_savedFilePath != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.orangeSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.orange),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FILE PDF BERHASIL DISIMPAN KE LOKAL',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.orangeDeep,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _savedFilePath!,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            color: AppColors.carbon,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _savedFilePath!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Lokasi file PDF disalin ke clipboard.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 14,
                              color: AppColors.orangeDeep,
                            ),
                            label: const Text(
                              'SALIN LOKASI FILE',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.orangeDeep,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEFEF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE57373)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _savePdfToLocal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      foregroundColor: AppColors.carbon,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: AppColors.carbon,
                            ),
                          )
                        : const Text(
                            'SIMPAN LAPORAN SEBAGAI PDF →',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerReadOnlyMechanicsTab extends StatelessWidget {
  final GajiinStore store;
  const _OwnerReadOnlyMechanicsTab({required this.store});

  @override
  Widget build(BuildContext context) {
    final mechanics = store.mechanics;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const _ReadOnlyBanner(),
        const SizedBox(height: 16),
        Text(
          'DAFTAR MEKANIK BENGKEL (${mechanics.length} ORANG)',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: mechanics.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final m = mechanics[index];
              final jobCount = store.transactionsByMechanic(m.id).length;
              return ListTile(
                leading: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.warmPaper,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    m.initials,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  m.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${m.phone} · ${m.specialty}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      m.isActive ? '● AKTIF' : '● CUTI',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: m.isActive
                            ? AppColors.orangeText
                            : AppColors.textMuted,
                      ),
                    ),
                    Text(
                      '$jobCount SERVIS/MG',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _OwnerReadOnlyTransactionsTab extends StatefulWidget {
  final GajiinStore store;
  const _OwnerReadOnlyTransactionsTab({required this.store});

  @override
  State<_OwnerReadOnlyTransactionsTab> createState() =>
      _OwnerReadOnlyTransactionsTabState();
}

class _OwnerReadOnlyTransactionsTabState
    extends State<_OwnerReadOnlyTransactionsTab> {
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.store.currentPeriod.label;
  }

  @override
  Widget build(BuildContext context) {
    final trxList = widget.store.transactionsInPeriod(_selectedPeriod);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const _ReadOnlyBanner(),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PERIODE MINGGUAN',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedPeriod,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceSoft,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
                items: widget.store.periods
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedPeriod = v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'TRANSAKSI SERVIS MOTOR · ${_selectedPeriod.toUpperCase()}',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: trxList.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final t = trxList[index];
              final mekName =
                  widget.store.findMechanicById(t.mechanicId)?.name ??
                  t.mechanicId;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TransactionTimeText(
                            key: ValueKey(
                              'owner_${t.id}_${t.serviceAt.microsecondsSinceEpoch}',
                            ),
                            transaction: t,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            t.dateLabel,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.motorcycleInfo.split('·').first.trim()} · $mekName',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${t.serviceType} · 80% ${formatRupiah(t.mechanicShare)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatRupiah(t.fee),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.orangeSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.orange),
      ),
      child: const Text(
        'MODE HANYA LIHAT (READ-ONLY) · TANPA TOMBOL TAMBAH / UBAH / HAPUS',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: AppColors.orangeDeep,
        ),
      ),
    );
  }
}
