import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gajiin/main.dart';
import 'package:gajiin/owner_report_pdf_service.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('GajiinApp widget test - Displays Login Screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GajiinApp());

    expect(find.text('GAJIIN'), findsWidgets);
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(find.text('Bengkel Gudang Motor · Padang'), findsOneWidget);
  });

  group('ServiceTransaction time label (Baru saja -> jam input setelah 1 menit)', () {
    test('menampilkan Baru saja selama < 1 menit lalu berubah ke jam input asli', () {
      final inputTime = DateTime(2026, 12, 19, 14, 25, 10);
      final trx = ServiceTransaction(
        id: 'TRX-099',
        serviceAt: inputTime,
        period: '13 – 19 Desember 2026',
        mechanicId: 'MKN-001',
        motorcycleInfo: 'Honda Vario 160 · BA 1234 XY',
        serviceType: 'Ganti Oli & Servis CVT',
        fee: 120000,
      );

      expect(trx.timeLabelAt(inputTime), 'Baru saja');
      expect(
        trx.timeLabelAt(inputTime.add(const Duration(seconds: 59))),
        'Baru saja',
      );
      expect(
        trx.timeLabelAt(inputTime.add(const Duration(minutes: 1))),
        '14.25',
      );
      expect(
        trx.timeLabelAt(inputTime.add(const Duration(minutes: 5))),
        '14.25',
      );
      // Data dummy di masa depan dibanding jam perangkat tidak boleh tampil "Baru saja".
      expect(
        trx.timeLabelAt(inputTime.subtract(const Duration(days: 30))),
        '14.25',
      );
    });

    testWidgets('TransactionTimeText otomatis berubah dari Baru saja ke jam input setelah 1 menit', (
      WidgetTester tester,
    ) async {
      final inputTime = DateTime(2026, 12, 19, 9, 5, 0);
      var currentTime = inputTime;
      final trx = ServiceTransaction(
        id: 'TRX-100',
        serviceAt: inputTime,
        period: '13 – 19 Desember 2026',
        mechanicId: 'MKN-001',
        motorcycleInfo: 'Yamaha NMAX 155 · BA 8812 RT',
        serviceType: 'Tune Up & Servis Injeksi',
        fee: 150000,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionTimeText(
              transaction: trx,
              nowProvider: () => currentTime,
            ),
          ),
        ),
      );

      expect(find.text('Baru saja'), findsOneWidget);

      currentTime = inputTime.add(const Duration(minutes: 1, milliseconds: 60));
      await tester.pump(const Duration(minutes: 1, milliseconds: 60));

      expect(find.text('Baru saja'), findsNothing);
      expect(find.text('09.05'), findsOneWidget);
    });
  });

  group('GajiinStore periode mingguan, auto-periode & data dummy', () {
    test('memiliki periode 13 – 19 Desember 2026 dan 3 periode minggu sebelumnya dengan data dummy lengkap', () {
      final store = GajiinStore();

      expect(store.periods, [
        '13 – 19 Desember 2026',
        '7 – 13 Desember 2026',
        '30 Nov – 6 Desember 2026',
        '23 – 29 November 2026',
      ]);
      expect(store.currentPeriod.label, '13 – 19 Desember 2026');

      for (final period in store.payPeriods) {
        final list = store.transactionsInPeriod(period.label);
        expect(
          list,
          isNotEmpty,
          reason: 'Periode ${period.label} harus punya dummy data',
        );
        for (final trx in list) {
          expect(
            period.contains(trx.serviceAt),
            isTrue,
            reason:
                '${trx.id} (${trx.serviceAt}) harus berada dalam rentang ${period.label}',
          );
        }
      }
    });

    test('transaksi dalam periode yang sudah ada tidak membuat periode baru dan tampil di paling atas', () {
      final store = GajiinStore();
      final beforePeriodCount = store.periods.length;
      final beforeTrxCount = store
          .transactionsInPeriod('13 – 19 Desember 2026')
          .length;

      final added = store.addTransaction(
        mechanicId: 'MKN-001',
        serviceType: 'Ganti Oli & Servis CVT',
        fee: 125000,
        motorcycleInfo: 'Honda Beat · BA 9999 ZZ',
        serviceAt: DateTime(2026, 12, 16, 11, 20),
      );

      expect(store.periods.length, beforePeriodCount);
      expect(added.period, '13 – 19 Desember 2026');
      final list = store.transactionsInPeriod('13 – 19 Desember 2026');
      expect(list.length, beforeTrxCount + 1);
      expect(list.first.id, added.id);
    });

    test('otomatis membuat periode baru saat transaksi melewati 1 minggu periode sebelumnya', () {
      final store = GajiinStore();
      final prevDecCount = store
          .transactionsInPeriod('13 – 19 Desember 2026')
          .length;

      // Input pada 22 Desember 2026 (melewati 13 – 19 Desember 2026)
      final trx1 = store.addTransaction(
        mechanicId: 'MKN-001',
        serviceType: 'Ganti Oli & Servis CVT',
        fee: 150000,
        motorcycleInfo: 'Honda Vario 160 · BA 1111 AA',
        serviceAt: DateTime(2026, 12, 22, 10, 30),
      );

      expect(trx1.period, '20 – 26 Desember 2026');
      expect(store.currentPeriod.label, '20 – 26 Desember 2026');
      expect(store.periods.first, '20 – 26 Desember 2026');
      expect(store.periods.length, 5);
      expect(store.transactionsInPeriod('20 – 26 Desember 2026').length, 1);
      expect(store.transactionsInPeriod('13 – 19 Desember 2026').length, prevDecCount);
      expect(store.isPayrollSaved('20 – 26 Desember 2026'), isFalse);

      // Input kedua di minggu yang sama (25 Desember 2026) masuk ke periode yang sama tanpa duplikasi
      final trx2 = store.addTransaction(
        mechanicId: 'MKN-002',
        serviceType: 'Tune Up & Servis Injeksi',
        fee: 200000,
        motorcycleInfo: 'Yamaha NMAX 155 · BA 2222 BB',
        serviceAt: DateTime(2026, 12, 25, 14, 15),
      );

      expect(trx2.period, '20 – 26 Desember 2026');
      expect(store.periods.length, 5);
      final newPeriodList = store.transactionsInPeriod('20 – 26 Desember 2026');
      expect(newPeriodList.length, 2);
      expect(newPeriodList.first.id, trx2.id);

      // Input melewati lintas tahun (29 Desember 2026 -> 27 Des 2026 – 2 Januari 2027)
      final trx3 = store.addTransaction(
        mechanicId: 'MKN-001',
        serviceType: 'Perbaikan Mesin Ringan',
        fee: 250000,
        motorcycleInfo: 'Honda PCX 160 · BA 3333 CC',
        serviceAt: DateTime(2026, 12, 29, 9, 0),
      );

      expect(trx3.period, '27 Des 2026 – 2 Januari 2027');
      expect(store.currentPeriod.label, '27 Des 2026 – 2 Januari 2027');
      expect(store.periods.length, 6);

      // Arsip mekanik otomatis memuat periode baru beserta total jasanya
      final andiArchives = store.archivesForMechanic('MKN-001');
      expect(andiArchives.first.period, '27 Des 2026 – 2 Januari 2027');
      expect(andiArchives.first.totalFee, 250000);
      expect(andiArchives[1].period, '20 – 26 Desember 2026');
      expect(andiArchives[1].totalFee, 150000);
    });

    test('transaksi pada tanggal lebih awal dari periode seed terlama otomatis membuat periode sesuai tanggalnya', () {
      final store = GajiinStore();

      final earlyTrx = store.addTransaction(
        mechanicId: 'MKN-003',
        serviceType: 'Servis Rem & Ganti Kampas',
        fee: 100000,
        motorcycleInfo: 'Honda Scoopy · BA 4444 DD',
        serviceAt: DateTime(2026, 11, 20, 8, 45),
      );

      expect(earlyTrx.period, '16 – 22 November 2026');
      expect(store.periods.last, '16 – 22 November 2026');
      expect(store.transactionsInPeriod('16 – 22 November 2026').length, 1);
    });
  });

  group('OwnerReportPdfService (simpan laporan PDF ke file lokal)', () {
    test('membuat file PDF valid dan menyimpannya ke direktori lokal', () async {
      final store = GajiinStore();
      final period = store.currentPeriod.label;
      final mechanics = store.mechanicsWithJobsIn(period);
      final rows = mechanics.map((m) {
        final jobs = store.transactionsByMechanic(m.id, period: period);
        final fee = store.totalFeeByMechanic(m.id, period: period);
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

      final tempDir = await Directory.systemTemp.createTemp('gajiin_pdf_test_');
      try {
        final saved = await OwnerReportPdfService.saveReportToLocalFile(
          period: period,
          rows: rows,
          totalFee: store.totalFeeInPeriod(period),
          totalMechanicShare: store.totalMechanicShareInPeriod(period),
          totalWorkshopShare: store.totalWorkshopShareInPeriod(period),
          totalServices: store.transactionsInPeriod(period).length,
          targetDirectory: tempDir,
          generatedAt: DateTime(2026, 12, 19, 17, 30),
        );

        final savedFile = saved.file!;
        expect(await savedFile.exists(), isTrue);
        expect(
          saved.displayPath.endsWith(
            'Laporan_Gaji_Gajiin_13-19_Desember_2026.pdf',
          ),
          isTrue,
        );
        final bytes = await savedFile.readAsBytes();
        expect(bytes.length, greaterThan(500));
        // Verifikasi signature standar file PDF ("%PDF-")
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });

  group('Tambah Mekanik (Admin) -> Login & Riwayat Transaksi (Role Mekanik)', () {
    test('mekanik baru dari Admin bisa login dengan username & passwordnya, sedangkan akun tak terdaftar ditolak', () {
      final store = GajiinStore();

      // Mekanik yang belum ditambahkan tidak boleh bisa login (meski pakai prefix mekanik.)
      expect(
        AuthService.authenticate(
          'mekanik.tidakada',
          '123456',
          mechanics: store.mechanics,
        ),
        isNull,
      );

      // Admin menambahkan mekanik baru dengan username & password khusus
      final created = store.addMechanic(
        name: 'Rizki Pratama',
        phone: '0812 1111 2222',
        specialty: 'Injeksi & Kelistrikan',
        username: 'rizki.bengkel',
        password: 'rahasia99',
        isActive: true,
      );

      expect(created.id, 'MKN-008');
      expect(store.isUsernameTaken('rizki.bengkel'), isTrue);
      expect(store.isUsernameTaken('RIZKI.BENGKEL'), isTrue);

      // Password salah ditolak
      expect(
        AuthService.authenticate(
          'rizki.bengkel',
          '123456',
          mechanics: store.mechanics,
        ),
        isNull,
      );

      // Username & password benar berhasil login dan mengembalikan mechanicId yang tepat
      final account = AuthService.authenticate(
        'Rizki.Bengkel',
        'rahasia99',
        mechanics: store.mechanics,
      );
      expect(account, isNotNull);
      expect(account!.role, UserRole.mekanik);
      expect(account.mechanicId, created.id);
      expect(account.name, 'Rizki Pratama');

      // Hapus mekanik lain lalu tambah mekanik baru: ID tidak boleh duplikat
      store.deleteMechanic('MKN-004');
      final another = store.addMechanic(
        name: 'Hendra Wijaya',
        phone: '0813 5555 6666',
        specialty: 'Mesin',
        username: 'hendra',
        isActive: true,
      );
      expect(another.id, 'MKN-009');

      // Mekanik yang dihapus tidak bisa login lagi
      expect(
        AuthService.authenticate(
          'mekanik.dedi',
          '123456',
          mechanics: store.mechanics,
        ),
        isNull,
      );
    });

    testWidgets('MekanikShell menampilkan data slip gaji & riwayat transaksi sesuai akun mekanik baru yang login', (
      WidgetTester tester,
    ) async {
      final store = GajiinStore();
      final created = store.addMechanic(
        name: 'Rizki Pratama',
        phone: '0812 1111 2222',
        specialty: 'Injeksi & Kelistrikan',
        username: 'rizki.bengkel',
        password: 'rahasia99',
        isActive: true,
      );

      // Sebelum ada transaksi: tampil nama mekanik baru & total Rp 0 (bukan Andi Saputra)
      await tester.pumpWidget(
        MaterialApp(
          home: MekanikShell(
            store: store,
            mechanicId: created.id,
            onLogout: () {},
          ),
        ),
      );

      expect(find.textContaining('RIZKI PRATAMA (MKN-008)'), findsOneWidget);
      expect(find.textContaining('ANDI SAPUTRA'), findsNothing);

      // Buka tab Riwayat Pekerjaan saat belum ada transaksi
      await tester.tap(find.text('Riwayat Pekerjaan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Belum ada riwayat transaksi servis motor untuk akun ini.'),
        findsOneWidget,
      );

      // Admin menambahkan transaksi untuk Rizki Pratama
      store.addTransaction(
        mechanicId: created.id,
        serviceType: 'Tune Up & Servis Injeksi',
        fee: 200000,
        motorcycleInfo: 'Yamaha NMAX 155 · BA 7777 RZ',
        serviceAt: DateTime(2026, 12, 18, 10, 0),
      );
      await tester.pumpAndSettle();

      // Riwayat transaksi mekanik langsung menampilkan transaksi miliknya (80% = Rp 160.000)
      expect(find.text('Yamaha NMAX 155 · BA 7777 RZ'), findsOneWidget);
      expect(find.text('+Rp 160.000'), findsOneWidget);
      expect(find.text('Bagian Anda (80%): Rp 160.000'), findsOneWidget);

      // Kembali ke tab Slip Gaji -> pendapatan bulan ini & arsip periode terbarui
      await tester.tap(find.text('Slip Gaji'));
      await tester.pumpAndSettle();
      expect(find.text('Rp 160.000'), findsWidgets);
    });
  });

  group('CRUD & Hapus Transaksi (Role Admin)', () {
    test('GajiinStore mendukung Create, Read, Update, Delete transaksi dengan validasi ketat', () {
      final store = GajiinStore();
      const period = '13 – 19 Desember 2026';
      final initialCount = store.transactionsInPeriod(period).length;
      final initialTotal = store.totalFeeInPeriod(period);

      // Validasi: tolak input tidak valid (fee <= 0, motor kosong, jasa kosong, mekanik tak ada)
      expect(
        () => store.addTransaction(
          mechanicId: 'MKN-001',
          serviceType: 'Ganti Oli & Servis CVT',
          fee: 0,
          motorcycleInfo: 'Honda Beat · BA 1111 AA',
        ),
        throwsArgumentError,
      );
      expect(
        () => store.addTransaction(
          mechanicId: 'MKN-001',
          serviceType: 'Ganti Oli & Servis CVT',
          fee: 100000,
          motorcycleInfo: '   ',
        ),
        throwsArgumentError,
      );
      expect(
        () => store.addTransaction(
          mechanicId: 'MKN-999',
          serviceType: 'Ganti Oli & Servis CVT',
          fee: 100000,
          motorcycleInfo: 'Honda Beat · BA 1111 AA',
        ),
        throwsArgumentError,
      );

      // CREATE
      final created = store.addTransaction(
        mechanicId: 'MKN-001',
        serviceType: '  Ganti Oli & Servis CVT  ',
        fee: 150000,
        motorcycleInfo: '  Honda Vario 160 · BA 1234 XY  ',
        serviceAt: DateTime(2026, 12, 19, 17, 0),
      );
      expect(created.id, 'TRX-047');
      expect(created.motorcycleInfo, 'Honda Vario 160 · BA 1234 XY');
      expect(created.serviceType, 'Ganti Oli & Servis CVT');
      expect(store.findTransactionById(created.id), isNotNull);
      expect(store.transactionsInPeriod(period).length, initialCount + 1);
      expect(store.totalFeeInPeriod(period), initialTotal + 150000);

      // Tandai payroll periode sudah disimpan, lalu UPDATE harus membatalkan status lunas
      store.markPayrollSaved(period);
      expect(store.isPayrollSaved(period), isTrue);

      final updated = store.updateTransaction(
        id: created.id,
        mechanicId: 'MKN-002',
        serviceType: 'Tune Up & Servis Injeksi',
        fee: 200000,
        motorcycleInfo: 'Yamaha NMAX 155 · BA 5678 CD',
      );
      expect(updated.mechanicId, 'MKN-002');
      expect(updated.fee, 200000);
      expect(updated.mechanicShare, 160000);
      expect(store.totalFeeInPeriod(period), initialTotal + 200000);
      expect(store.isPayrollSaved(period), isFalse);

      // Tandai payroll tersimpan lagi, lalu DELETE harus menghapus data & reset status payroll
      store.markPayrollSaved(period);
      final removed = store.deleteTransaction(created.id);
      expect(removed, isNotNull);
      expect(removed!.id, created.id);
      expect(store.findTransactionById(created.id), isNull);
      expect(store.transactionsInPeriod(period).length, initialCount);
      expect(store.totalFeeInPeriod(period), initialTotal);
      expect(store.isPayrollSaved(period), isFalse);

      // Menghapus ID yang tidak ada mengembalikan null
      expect(store.deleteTransaction('TRX-999'), isNull);

      // Transaksi baru setelah hapus tidak boleh menggunakan ulang ID yang baru dihapus
      final next = store.addTransaction(
        mechanicId: 'MKN-001',
        serviceType: 'Servis Rem & Ganti Kampas',
        fee: 90000,
        motorcycleInfo: 'Honda Scoopy · BA 4321 EF',
        serviceAt: DateTime(2026, 12, 19, 17, 15),
      );
      expect(next.id, 'TRX-048');
    });

    testWidgets('AdminShell dapat menghapus transaksi dengan dialog konfirmasi dan memperbarui total', (
      WidgetTester tester,
    ) async {
      final store = GajiinStore();
      const period = '13 – 19 Desember 2026';
      final initialCount = store.transactionsInPeriod(period).length;
      final target = store.findTransactionById('TRX-046')!;
      final initialTotal = store.totalFeeInPeriod(period);

      await tester.pumpWidget(
        MaterialApp(
          home: AdminShell(store: store, onLogout: () {}),
        ),
      );

      // Pindah ke tab Transaksi
      await tester.tap(find.text('Transaksi'));
      await tester.pumpAndSettle();

      expect(find.text('TRX-046'), findsOneWidget);

      // Tekan tombol hapus pada TRX-046 -> muncul dialog konfirmasi
      final deleteButton = find.byKey(const ValueKey('delete_trx_TRX-046'));
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(find.text('Hapus Transaksi?'), findsOneWidget);

      // Tekan BATAL -> transaksi tidak terhapus
      await tester.tap(find.text('BATAL'));
      await tester.pumpAndSettle();
      expect(store.findTransactionById('TRX-046'), isNotNull);

      // Tekan hapus lagi lalu konfirmasi HAPUS
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('HAPUS'));
      await tester.pumpAndSettle();

      expect(store.findTransactionById('TRX-046'), isNull);
      expect(store.transactionsInPeriod(period).length, initialCount - 1);
      expect(store.totalFeeInPeriod(period), initialTotal - target.fee);
      expect(find.text('TRX-046'), findsNothing);
    });
  });
}
