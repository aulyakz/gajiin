import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';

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
  final bool isActive;

  const Mechanic({
    required this.id,
    required this.name,
    required this.phone,
    required this.specialty,
    required this.username,
    this.isActive = true,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  Mechanic copyWith({
    String? name,
    String? phone,
    String? specialty,
    String? username,
    bool? isActive,
  }) {
    return Mechanic(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      specialty: specialty ?? this.specialty,
      username: username ?? this.username,
      isActive: isActive ?? this.isActive,
    );
  }
}

class ServiceTransaction {
  final String id;
  final String dateLabel;
  final String timeLabel;
  final String period;
  final String mechanicId;
  final String motorcycleInfo;
  final String serviceType;
  final int fee;

  const ServiceTransaction({
    required this.id,
    required this.dateLabel,
    required this.timeLabel,
    required this.period,
    required this.mechanicId,
    required this.motorcycleInfo,
    required this.serviceType,
    required this.fee,
  });

  // Pembagian hasil otomatis sesuai kesepakatan Bengkel Gudang Motor
  int get mechanicShare => (fee * 0.8).round();
  int get workshopShare => fee - mechanicShare;
}

class WeeklyArchive {
  final String period;
  final String payDate;
  final int serviceCount;
  final int totalFee;
  final bool isPaid;

  const WeeklyArchive({
    required this.period,
    required this.payDate,
    required this.serviceCount,
    required this.totalFee,
    this.isPaid = true,
  });

  int get mechanicShare => (totalFee * 0.8).round();
  int get workshopShare => totalFee - mechanicShare;
}

// ============================================================================
// STATE APLIKASI TERPUSAT (In-Memory untuk Demo & Prototype)
// ============================================================================

class GajiinStore extends ChangeNotifier {
  static const currentPeriod = '7 – 13 Desember 2026';

  GajiinStore() {
    _initFirestoreSync();
  }

  void _initFirestoreSync() {
    try {
      FirebaseFirestore.instance
          .collection('transactions')
          .snapshots()
          .listen((snapshot) {
        if (snapshot.docs.isNotEmpty) {
          final loaded = <ServiceTransaction>[];
          for (final doc in snapshot.docs) {
            final data = doc.data();
            loaded.add(
              ServiceTransaction(
                id: doc.id,
                dateLabel: data['dateLabel'] ?? 'DES',
                timeLabel: data['timeLabel'] ?? '00:00',
                period: data['period'] ?? currentPeriod,
                mechanicId: data['mechanicId'] ?? 'MKN-001',
                motorcycleInfo: data['motorcycleInfo'] ?? '',
                serviceType: data['serviceType'] ?? '',
                fee: (data['fee'] as num?)?.toInt() ?? 0,
              ),
            );
          }
          if (loaded.isNotEmpty) {
            _transactions.clear();
            _transactions.addAll(loaded);
            notifyListeners();
          }
        } else {
          // Jika database Firestore di cloud masih kosong, otomatis push seluruh data awal!
          _seedInitialDataToFirestore();
        }
      }, onError: (e) {
        debugPrint('Firestore sync note: $e');
      });
    } catch (e) {
      debugPrint('Firestore listener note: $e');
    }
  }

  void _seedInitialDataToFirestore() {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final collection = FirebaseFirestore.instance.collection('transactions');
      for (final trx in _transactions) {
        final docRef = collection.doc();
        batch.set(docRef, {
          'dateLabel': trx.dateLabel,
          'timeLabel': trx.timeLabel,
          'period': trx.period,
          'mechanicId': trx.mechanicId,
          'motorcycleInfo': trx.motorcycleInfo,
          'serviceType': trx.serviceType,
          'fee': trx.fee,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      batch.commit();
    } catch (e) {
      debugPrint('Auto-seed note: $e');
    }
  }

  final List<String> periods = const [
    '7 – 13 Desember 2026',
    '30 Nov – 6 Desember 2026',
    '23 – 29 November 2026',
  ];

  // 7 mekanik Cabang Utama Jl. Prof. Dr. Hamka, Padang
  final List<Mechanic> _mechanics = [
    const Mechanic(
      id: 'MKN-001',
      name: 'Andi Saputra',
      phone: '0812 3456 7890',
      specialty: 'Matic & CVT',
      username: 'mekanik.andi',
    ),
    const Mechanic(
      id: 'MKN-002',
      name: 'Budi Santoso',
      phone: '0812 9876 5432',
      specialty: 'Mesin & Tune Up',
      username: 'mekanik.budi',
    ),
    const Mechanic(
      id: 'MKN-003',
      name: 'Candra Wijaya',
      phone: '0857 1122 3344',
      specialty: 'Kelistrikan & Injeksi',
      username: 'mekanik.candra',
    ),
    const Mechanic(
      id: 'MKN-004',
      name: 'Dedi Kurniawan',
      phone: '0821 5566 7788',
      specialty: 'Servis Rem & Oli',
      username: 'mekanik.dedi',
      isActive: false,
    ),
    const Mechanic(
      id: 'MKN-005',
      name: 'Eko Pratama',
      phone: '0813 4411 2299',
      specialty: 'Tune Up & Karburator',
      username: 'mekanik.eko',
    ),
    const Mechanic(
      id: 'MKN-006',
      name: 'Fajar Hidayat',
      phone: '0822 7788 9900',
      specialty: 'Servis Rutin Motor',
      username: 'mekanik.fajar',
    ),
    const Mechanic(
      id: 'MKN-007',
      name: 'Gilang Ramadhan',
      phone: '0852 6611 4433',
      specialty: 'Kaki-Kaki & Rantai',
      username: 'mekanik.gilang',
    ),
  ];

  // Transaksi jasa sepeda motor periode berjalan
  final List<ServiceTransaction> _transactions = [
    const ServiceTransaction(
      id: 'TRX-108',
      dateLabel: '07 DES',
      timeLabel: '08.15',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Honda Vario 160 · BA 4521 QX',
      serviceType: 'Ganti Oli & Servis CVT',
      fee: 120000,
    ),
    const ServiceTransaction(
      id: 'TRX-107',
      dateLabel: '07 DES',
      timeLabel: '09.30',
      period: currentPeriod,
      mechanicId: 'MKN-002',
      motorcycleInfo: 'Yamaha NMAX 155 · BA 8812 RT',
      serviceType: 'Tune Up & Servis Injeksi',
      fee: 150000,
    ),
    const ServiceTransaction(
      id: 'TRX-106',
      dateLabel: '08 DES',
      timeLabel: '10.45',
      period: currentPeriod,
      mechanicId: 'MKN-003',
      motorcycleInfo: 'Honda Beat · BA 3308 EF',
      serviceType: 'Servis Rem & Kelistrikan',
      fee: 85000,
    ),
    const ServiceTransaction(
      id: 'TRX-105',
      dateLabel: '08 DES',
      timeLabel: '13.10',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Yamaha Aerox 155 · BA 2910 AB',
      serviceType: 'Perbaikan Mesin Ringan',
      fee: 250000,
    ),
    const ServiceTransaction(
      id: 'TRX-104',
      dateLabel: '09 DES',
      timeLabel: '09.00',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Honda PCX 160 · BA 6112 CD',
      serviceType: 'Tune Up & Ganti V-Belt',
      fee: 180000,
    ),
    const ServiceTransaction(
      id: 'TRX-103',
      dateLabel: '10 DES',
      timeLabel: '11.20',
      period: currentPeriod,
      mechanicId: 'MKN-002',
      motorcycleInfo: 'Honda Scoopy · BA 7741 KL',
      serviceType: 'Ganti Oli & Cek Rem',
      fee: 75000,
    ),
    const ServiceTransaction(
      id: 'TRX-102',
      dateLabel: '11 DES',
      timeLabel: '14.05',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Honda Beat Street · BA 3308 EF',
      serviceType: 'Servis Rem & Ganti Oli',
      fee: 95000,
    ),
    const ServiceTransaction(
      id: 'TRX-101',
      dateLabel: '12 DES',
      timeLabel: '15.40',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Yamaha Mio M3 · BA 5104 GH',
      serviceType: 'Servis Kelistrikan & Cek Aki',
      fee: 110000,
    ),
    const ServiceTransaction(
      id: 'TRX-100',
      dateLabel: '12 DES',
      timeLabel: '16.15',
      period: currentPeriod,
      mechanicId: 'MKN-001',
      motorcycleInfo: 'Honda Supra X 125 · BA 1920 MN',
      serviceType: 'Overhaul Karburator & Rantai',
      fee: 245000,
    ),
    const ServiceTransaction(
      id: 'TRX-099',
      dateLabel: '13 DES',
      timeLabel: '10.00',
      period: currentPeriod,
      mechanicId: 'MKN-002',
      motorcycleInfo: 'Yamaha Vixion · BA 4012 OP',
      serviceType: 'Perbaikan Kopling & Tune Up',
      fee: 325000,
    ),
    const ServiceTransaction(
      id: 'TRX-098',
      dateLabel: '13 DES',
      timeLabel: '13.30',
      period: currentPeriod,
      mechanicId: 'MKN-003',
      motorcycleInfo: 'Honda CB150R · BA 9023 QR',
      serviceType: 'Perbaikan Spul & Kiprok',
      fee: 215000,
    ),
  ];

  // Arsip minggu sebelumnya untuk riwayat slip Mekanik
  final List<WeeklyArchive> _previousArchives = const [
    WeeklyArchive(
      period: '30 Nov – 6 Desember 2026',
      payDate: '6 Desember 2026',
      serviceCount: 7,
      totalFee: 950000,
    ),
    WeeklyArchive(
      period: '23 – 29 November 2026',
      payDate: '29 November 2026',
      serviceCount: 9,
      totalFee: 1100000,
    ),
  ];

  bool _isPayrollSaved = false;

  List<Mechanic> get mechanics => List.unmodifiable(_mechanics);
  List<ServiceTransaction> get transactions => List.unmodifiable(_transactions);
  List<WeeklyArchive> get previousArchives => _previousArchives;
  bool get isPayrollSaved => _isPayrollSaved;

  Mechanic? findMechanicById(String id) {
    for (final m in _mechanics) {
      if (m.id == id) return m;
    }
    return null;
  }

  List<ServiceTransaction> transactionsByMechanic(String mechanicId) {
    return _transactions.where((t) => t.mechanicId == mechanicId).toList();
  }

  int totalFeeByMechanic(String mechanicId) {
    return transactionsByMechanic(mechanicId)
        .fold(0, (total, item) => total + item.fee);
  }

  int get totalAllFees => _transactions.fold(0, (total, t) => total + t.fee);
  int get totalAllMechanicShare => (totalAllFees * 0.8).round();
  int get totalAllWorkshopShare => totalAllFees - totalAllMechanicShare;

  // CRUD Mekanik (khusus Role Admin)
  void addMechanic({
    required String name,
    required String phone,
    required String specialty,
    required String username,
    required bool isActive,
  }) {
    final nextNum = (_mechanics.length + 1).toString().padLeft(3, '0');
    _mechanics.insert(
      0,
      Mechanic(
        id: 'MKN-$nextNum',
        name: name,
        phone: phone,
        specialty: specialty,
        username: username,
        isActive: isActive,
      ),
    );
    notifyListeners();
  }

  void updateMechanic(Mechanic updated) {
    final index = _mechanics.indexWhere((m) => m.id == updated.id);
    if (index != -1) {
      _mechanics[index] = updated;
      notifyListeners();
    }
  }

  void deleteMechanic(String id) {
    _mechanics.removeWhere((m) => m.id == id);
    notifyListeners();
  }

  // Catat Transaksi Jasa Motor (khusus Role Admin)
  void addTransaction({
    required String dateLabel,
    required String mechanicId,
    required String serviceType,
    required int fee,
    required String motorcycleInfo,
  }) {
    final nextNum = 109 + _transactions.length;
    _transactions.insert(
      0,
      ServiceTransaction(
        id: 'TRX-$nextNum',
        dateLabel: dateLabel,
        timeLabel: 'Baru saja',
        period: currentPeriod,
        mechanicId: mechanicId,
        motorcycleInfo: motorcycleInfo,
        serviceType: serviceType,
        fee: fee,
      ),
    );
    _isPayrollSaved = false;
    notifyListeners();

    try {
      FirebaseFirestore.instance.collection('transactions').add({
        'dateLabel': dateLabel,
        'timeLabel': 'Baru saja',
        'period': currentPeriod,
        'mechanicId': mechanicId,
        'motorcycleInfo': motorcycleInfo,
        'serviceType': serviceType,
        'fee': fee,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Firestore write note: $e');
    }
  }

  void markPayrollSaved() {
    _isPayrollSaved = true;
    notifyListeners();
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
  UserRole? _activeRole;

  void _handleLogin(UserRole role) {
    setState(() => _activeRole = role);
  }

  void _handleLogout() {
    setState(() => _activeRole = null);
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
    switch (_activeRole) {
      case UserRole.mekanik:
        return MekanikShell(store: _store, onLogout: _handleLogout);
      case UserRole.admin:
        return AdminShell(store: _store, onLogout: _handleLogout);
      case UserRole.owner:
        return OwnerShell(store: _store, onLogout: _handleLogout);
      case null:
        return LoginScreen(onLoginSuccess: _handleLogin);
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

  const UserAccount({
    required this.username,
    required this.password,
    required this.role,
    required this.name,
  });
}

class AuthService {
  static const List<UserAccount> registeredAccounts = [
    UserAccount(
      username: 'mekanik.andi',
      password: '123456',
      role: UserRole.mekanik,
      name: 'Andi Saputra (Mekanik)',
    ),
    UserAccount(
      username: 'mekanik.budi',
      password: '123456',
      role: UserRole.mekanik,
      name: 'Budi Santoso (Mekanik)',
    ),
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

  static UserAccount? authenticate(String username, String password) {
    final cleanUser = username.trim().toLowerCase();
    final cleanPass = password.trim();

    for (final acc in registeredAccounts) {
      if (acc.username.toLowerCase() == cleanUser && acc.password == cleanPass) {
        return acc;
      }
    }
    // Mendukung mekanik terdaftar lainnya dengan prefix 'mekanik.' dan password '123456'
    if (cleanUser.startsWith('mekanik.') && cleanPass == '123456') {
      return UserAccount(
        username: cleanUser,
        password: cleanPass,
        role: UserRole.mekanik,
        name: cleanUser,
      );
    }
    return null;
  }
}

// ============================================================================
// FITUR 1: LOGIN & AUTENTIKASI BERBASIS USERNAME & PASSWORD
// ============================================================================

class LoginScreen extends StatefulWidget {
  final ValueChanged<UserRole> onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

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

    final account = AuthService.authenticate(username, password);
    if (account == null) {
      setState(() {
        _errorMessage =
            'Username atau password salah. Periksa kembali akun Anda.';
      });
      return;
    }

    setState(() => _errorMessage = null);
    widget.onLoginSuccess(account.role);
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
  final VoidCallback onLogout;

  const MekanikShell({super.key, required this.store, required this.onLogout});

  @override
  State<MekanikShell> createState() => _MekanikShellState();
}

class _MekanikShellState extends State<MekanikShell> {
  // Akun mekanik yang sedang login pada demo ini: Andi Saputra (MKN-001)
  static const _currentMechanicId = 'MKN-001';
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final mechanic =
            widget.store.findMechanicById(_currentMechanicId) ??
            widget.store.mechanics.first;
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
                        currentJobs: myJobs,
                        previousArchives: widget.store.previousArchives,
                        isPayrollSaved: widget.store.isPayrollSaved,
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
  final List<ServiceTransaction> currentJobs;
  final List<WeeklyArchive> previousArchives;
  final bool isPayrollSaved;
  final VoidCallback onOpenHistory;

  const _MekanikSlipArchiveTab({
    required this.mechanic,
    required this.currentJobs,
    required this.previousArchives,
    required this.isPayrollSaved,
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
    _selectedPeriod = GajiinStore.currentPeriod;
  }

  @override
  Widget build(BuildContext context) {
    final currentFee = widget.currentJobs.fold(0, (total, item) => total + item.fee);
    final currentWeek = WeeklyArchive(
      period: GajiinStore.currentPeriod,
      payDate: '13 Desember 2026',
      serviceCount: widget.currentJobs.length,
      totalFee: currentFee,
      isPaid: widget.isPayrollSaved,
    );
    final monthlyTotal =
        currentWeek.mechanicShare + widget.previousArchives.first.mechanicShare;

    final allPeriods = [
      currentWeek,
      ...widget.previousArchives,
    ];

    final selectedArchive = allPeriods.firstWhere(
      (a) => a.period == _selectedPeriod,
      orElse: () => currentWeek,
    );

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
                '${widget.mechanic.name.toUpperCase()} (${widget.mechanic.id}) · DESEMBER 2026',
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
                'PENDAPATAN 80% BULAN INI · ${widget.currentJobs.length + widget.previousArchives.first.serviceCount} SERVIS MOTOR',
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
          isLatest: selectedArchive.period == GajiinStore.currentPeriod,
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.orangeSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Privasi Akun: Sistem otomatis hanya menampilkan slip gaji milik ${widget.mechanic.name} tanpa akses menu Admin/Owner.',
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
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'SLIP GAJI DIGITAL · GAJIIN',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'NO. 1226-W2-001',
                            style: TextStyle(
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
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Slip gaji ${archive.period} disimpan sebagai PDF.',
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.carbon,
                          side: const BorderSide(
                            color: AppColors.carbon,
                            width: 1.5,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'UNDUH PDF',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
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
          child: ListView.separated(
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
    bool isActive = existing?.isActive ?? true;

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
                    const SizedBox(height: 14),
                    _modalField('Nama Lengkap Mekanik *', nameCtrl),
                    const SizedBox(height: 10),
                    _modalField('Nomor HP / WhatsApp *', phoneCtrl),
                    const SizedBox(height: 10),
                    _modalField('Keahlian Sepeda Motor *', specCtrl),
                    const SizedBox(height: 10),
                    _modalField('Username Login Mekanik *', userCtrl),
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
                          if (nameCtrl.text.trim().isEmpty ||
                              phoneCtrl.text.trim().isEmpty) {
                            return;
                          }
                          if (existing == null) {
                            widget.store.addMechanic(
                              name: nameCtrl.text.trim(),
                              phone: phoneCtrl.text.trim(),
                              specialty: specCtrl.text.trim().isEmpty
                                  ? 'Servis Sepeda Motor'
                                  : specCtrl.text.trim(),
                              username: userCtrl.text.trim().isEmpty
                                  ? 'mekanik.baru'
                                  : userCtrl.text.trim(),
                              isActive: isActive,
                            );
                          } else {
                            widget.store.updateMechanic(
                              existing.copyWith(
                                name: nameCtrl.text.trim(),
                                phone: phoneCtrl.text.trim(),
                                specialty: specCtrl.text.trim(),
                                username: userCtrl.text.trim(),
                                isActive: isActive,
                              ),
                            );
                          }
                          Navigator.of(ctx).pop();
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

  Widget _modalField(String label, TextEditingController ctrl) {
    return TextField(
      controller: ctrl,
      decoration: InputDecoration(
        labelText: label,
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
                  '${m.phone} · ${m.specialty}',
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
  void _openAddTransactionModal() {
    final activeMechanics = widget.store.mechanics
        .where((m) => m.isActive)
        .toList();
    String selectedMechanicId = activeMechanics.first.id;
    String selectedService = 'Ganti Oli & Servis CVT';
    final feeCtrl = TextEditingController();
    final motorCtrl = TextEditingController();
    String? validationError;

    const serviceTypes = [
      'Ganti Oli & Servis CVT',
      'Tune Up & Servis Injeksi',
      'Servis Rem & Ganti Kampas',
      'Perbaikan Mesin Ringan',
      'Servis Kelistrikan & Cek Aki',
    ];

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
                    const Text(
                      'Catat Jasa Sepeda Motor',
                      style: TextStyle(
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
                      items: activeMechanics
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.id,
                              child: Text('${m.name} (${m.id})'),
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
                          // Validasi sesuai BPMN: tolak jika data belum lengkap
                          if (parsedFee <= 0 || motorCtrl.text.trim().isEmpty) {
                            setModalState(() {
                              validationError = 'Data belum lengkap! Isi biaya jasa (> 0) dan tipe sepeda motor.';
                            });
                            return;
                          }
                          widget.store.addTransaction(
                            dateLabel: 'HARI INI',
                            mechanicId: selectedMechanicId,
                            serviceType: selectedService,
                            fee: parsedFee,
                            motorcycleInfo: motorCtrl.text.trim(),
                          );
                          Navigator.of(ctx).pop();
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
                          'SIMPAN TRANSAKSI JASA →',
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
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final trxList = widget.store.transactions;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
          children: [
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
                  const Text(
                    'TOTAL JASA MINGGU INI · 7–13 DES 2026',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.orangeSoft,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    formatRupiah(widget.store.totalAllFees),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${trxList.length} SERVIS MOTOR · 80% ${formatRupiah(widget.store.totalAllMechanicShare)} · 20% ${formatRupiah(widget.store.totalAllWorkshopShare)}',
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
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 54,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.timeLabel,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                t.id,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 9,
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
                        Text(
                          formatRupiah(t.fee),
                          style: const TextStyle(
                            fontSize: 14,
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
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton.extended(
            onPressed: _openAddTransactionModal,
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
  final Set<String> _selectedIds = {'MKN-001', 'MKN-002', 'MKN-003'};
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.store.periods.first;
  }

  @override
  Widget build(BuildContext context) {
    // Hanya tampilkan mekanik yang memiliki transaksi pada periode berjalan
    final mechanicsWithJobs = widget.store.mechanics
        .where((m) => widget.store.totalFeeByMechanic(m.id) > 0)
        .toList();

    int totalSelectedFee = 0;
    for (final m in mechanicsWithJobs) {
      if (_selectedIds.contains(m.id)) {
        totalSelectedFee += widget.store.totalFeeByMechanic(m.id);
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
                      widget.store.isPayrollSaved ? 'TERSIMPAN' : 'SIAP SIMPAN',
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
          'PILIH MEKANIK (${_selectedIds.length} / ${mechanicsWithJobs.length} DIPILIH)',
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
            itemCount: mechanicsWithJobs.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final m = mechanicsWithJobs[index];
              final fee = widget.store.totalFeeByMechanic(m.id);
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
            onPressed: _selectedIds.isEmpty
                ? null
                : () {
                    widget.store.markPayrollSaved();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Gaji mingguan (${formatRupiah(totalMechanicPay)}) tersimpan & diterbitkan ke slip mekanik.',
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
// ROLE 3: OWNER (Laporan Mingguan, Cetak/PDF & Lihat Data Read-Only)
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
  String _selectedPeriod = GajiinStore.currentPeriod;

  @override
  Widget build(BuildContext context) {
    final mechanicsWithJobs = widget.store.mechanics
        .where((m) => widget.store.totalFeeByMechanic(m.id) > 0)
        .toList();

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
              '${widget.store.transactions.length} SERVIS MOTOR',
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
              final jobs = widget.store.transactionsByMechanic(m.id);
              final fee = widget.store.totalFeeByMechanic(m.id);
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

        // Kartu Ringkasan Gelap + Tombol Ekspor PDF / Cetak Printer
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
                formatRupiah(widget.store.totalAllMechanicShare),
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
                'TOTAL JASA ${formatRupiah(widget.store.totalAllFees)} · BENGKEL (20%) ${formatRupiah(widget.store.totalAllWorkshopShare)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.orange,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _openPrintPreview(context, isPdf: true),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _openPrintPreview(context, isPdf: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.textSecondary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'CETAK PRINTER',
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
            ],
          ),
        ),
      ],
    );
  }

  void _openPrintPreview(BuildContext context, {required bool isPdf}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _OwnerExportPreviewPage(
          store: widget.store,
          period: _selectedPeriod,
          initialPdf: isPdf,
        ),
      ),
    );
  }
}

class _OwnerExportPreviewPage extends StatefulWidget {
  final GajiinStore store;
  final String period;
  final bool initialPdf;

  const _OwnerExportPreviewPage({
    required this.store,
    required this.period,
    required this.initialPdf,
  });

  @override
  State<_OwnerExportPreviewPage> createState() =>
      _OwnerExportPreviewPageState();
}

class _OwnerExportPreviewPageState extends State<_OwnerExportPreviewPage> {
  late bool _isPdf;
  bool _includeSignature = true;
  bool _includeDetails = false;

  @override
  void initState() {
    super.initState();
    _isPdf = widget.initialPdf;
  }

  @override
  Widget build(BuildContext context) {
    final mechanicsWithJobs = widget.store.mechanics
        .where((m) => widget.store.totalFeeByMechanic(m.id) > 0)
        .toList();

    return Scaffold(
      body: Column(
        children: [
          RoleHeader(
            kicker: 'GAJIIN · OUTPUT LAPORAN',
            title: 'Cetak / PDF',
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
                Row(
                  children: [
                    Expanded(
                      child: _outputOptionCard(
                        title: 'Simpan PDF',
                        subtitle: 'Arsip digital siap kirim',
                        selected: _isPdf,
                        onTap: () => setState(() => _isPdf = true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _outputOptionCard(
                        title: 'Cetak Fisik',
                        subtitle: 'Kirim ke printer bengkel',
                        selected: !_isPdf,
                        onTap: () => setState(() => _isPdf = false),
                      ),
                    ),
                  ],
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
                        'LAPORAN GAJI MEKANIK MINGGUAN (${widget.period})',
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
                                  widget.store.totalFeeByMechanic(m.id),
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
                                  (widget.store.totalFeeByMechanic(m.id) * 0.8)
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
                                  formatRupiah(
                                    widget.store.totalAllMechanicShare,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'BENGKEL 20%: ${formatRupiah(widget.store.totalAllWorkshopShare)}',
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
                      if (_includeSignature) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'OWNER: BAKHTIAR · ADMIN: RYAN MUNANDAR',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      CheckboxListTile(
                        value: _includeSignature,
                        activeColor: AppColors.orange,
                        title: const Text(
                          'Sertakan tanda tangan Owner & Admin',
                          style: TextStyle(fontSize: 13),
                        ),
                        onChanged: (v) =>
                            setState(() => _includeSignature = v ?? true),
                      ),
                      const Divider(height: 1, color: AppColors.divider),
                      CheckboxListTile(
                        value: _includeDetails,
                        activeColor: AppColors.orange,
                        title: Text(
                          'Sertakan rincian ${widget.store.transactions.length} servis motor',
                          style: const TextStyle(fontSize: 13),
                        ),
                        onChanged: (v) =>
                            setState(() => _includeDetails = v ?? false),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      final actionLabel = _isPdf
                          ? 'Laporan PDF (${widget.period}) berhasil disimpan.'
                          : 'Laporan (${widget.period}) dikirim ke printer bengkel.';
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(actionLabel)));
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
                      _isPdf
                          ? 'SIMPAN LAPORAN SEBAGAI PDF →'
                          : 'CETAK LAPORAN KE PRINTER →',
                      style: const TextStyle(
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

  Widget _outputOptionCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.orange : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              selected ? '✓ DIPILIH' : 'PILIH',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: selected ? AppColors.orangeText : AppColors.textMuted,
              ),
            ),
          ],
        ),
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

class _OwnerReadOnlyTransactionsTab extends StatelessWidget {
  final GajiinStore store;
  const _OwnerReadOnlyTransactionsTab({required this.store});

  @override
  Widget build(BuildContext context) {
    final trxList = store.transactions;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const _ReadOnlyBanner(),
        const SizedBox(height: 16),
        Text(
          'TRANSAKSI SERVIS MOTOR · ${GajiinStore.currentPeriod.toUpperCase()}',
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
                  store.findMechanicById(t.mechanicId)?.name ?? t.mechanicId;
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
                        t.dateLabel,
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
