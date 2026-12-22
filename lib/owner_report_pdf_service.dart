import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class SavedPdfResult {
  final String fileName;
  final String displayPath;
  final File? file;

  const SavedPdfResult({
    required this.fileName,
    required this.displayPath,
    this.file,
  });
}

class OwnerMechanicReportRow {
  final String mechanicId;
  final String mechanicName;
  final int serviceCount;
  final int totalFee;
  final int mechanicShare;
  final int workshopShare;

  const OwnerMechanicReportRow({
    required this.mechanicId,
    required this.mechanicName,
    required this.serviceCount,
    required this.totalFee,
    required this.mechanicShare,
    required this.workshopShare,
  });
}

class OwnerReportPdfService {
  static const _monthShortId = [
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

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');

  /// Mengonversi karakter non-ASCII umum (seperti en-dash / bullet) ke ASCII
  /// agar font Helvetica standar pada PDF selalu merender karakter secara rapi.
  static String _pdfSafeText(String input) {
    return input
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .replaceAll('\u00B7', '|');
  }

  static String _formatRupiah(int amount) {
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
    return '${isNegative ? '-Rp ' : 'Rp '}$buffer';
  }

  /// Membentuk nama file PDF yang aman untuk sistem berkas lokal.
  static String buildFileName(String period) {
    final sanitized = _pdfSafeText(period)
        .replaceAll(RegExp(r'\s*-\s*'), '-')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
    final suffix = sanitized.isEmpty ? 'Mingguan' : sanitized;
    return 'Laporan_Gaji_Gajiin_$suffix.pdf';
  }

  /// Menghasilkan byte dokumen PDF A4 laporan gaji mingguan Owner.
  static Future<Uint8List> generateReportPdfBytes({
    required String period,
    required List<OwnerMechanicReportRow> rows,
    required int totalFee,
    required int totalMechanicShare,
    required int totalWorkshopShare,
    required int totalServices,
    DateTime? generatedAt,
  }) async {
    final now = generatedAt ?? DateTime.now();
    final printedAt =
        '${_twoDigits(now.day)} ${_monthShortId[now.month - 1]} ${now.year}, '
        '${_twoDigits(now.hour)}.${_twoDigits(now.minute)}';
    final safePeriod = _pdfSafeText(period);

    const orange = PdfColor.fromInt(0xFFF05A19);
    const carbon = PdfColor.fromInt(0xFF181614);
    const muted = PdfColor.fromInt(0xFF6B655E);
    const border = PdfColor.fromInt(0xFFE5DFD5);
    const surfaceSoft = PdfColor.fromInt(0xFFF9F6F1);

    final doc = pw.Document(
      title: 'Laporan Gaji Mekanik - $safePeriod',
      author: 'GAJIIN - Bengkel Gudang Motor',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 12),
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: border, width: 0.8)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Dokumen dihasilkan otomatis oleh aplikasi GAJIIN',
                style: const pw.TextStyle(fontSize: 8.5, color: muted),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8.5, color: muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          // Kop Laporan
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'GAJIIN | BENGKEL GUDANG MOTOR',
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: carbon,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Jl. Prof. Dr. Hamka, Padang',
                    style: const pw.TextStyle(fontSize: 9.5, color: muted),
                  ),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: pw.BoxDecoration(
                  color: orange,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  'BAGI HASIL 80 : 20',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(height: 2.5, color: orange),
          pw.SizedBox(height: 14),

          // Metadata Periode
          pw.Text(
            'LAPORAN GAJI MEKANIK MINGGUAN',
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: carbon,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: surfaceSoft,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: border),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _metaColumn('PERIODE MINGGUAN', safePeriod, carbon, muted),
                _metaColumn(
                  'TOTAL SERVIS',
                  '$totalServices Servis Motor',
                  carbon,
                  muted,
                ),
                _metaColumn('TANGGAL SIMPAN', printedAt, carbon, muted),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Tabel Rincian per Mekanik
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: border, width: 0.7),
            headerDecoration: const pw.BoxDecoration(color: carbon),
            headerHeight: 26,
            cellHeight: 24,
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5, color: carbon),
            oddRowDecoration: const pw.BoxDecoration(color: surfaceSoft),
            cellAlignments: {
              0: pw.Alignment.center,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
            },
            headers: const [
              'No',
              'Mekanik',
              'Servis',
              'Total Jasa',
              'Gaji (80%)',
              'Bengkel (20%)',
            ],
            data: [
              for (int i = 0; i < rows.length; i++)
                [
                  '${i + 1}',
                  '${_pdfSafeText(rows[i].mechanicName)} (${rows[i].mechanicId})',
                  '${rows[i].serviceCount}',
                  _formatRupiah(rows[i].totalFee),
                  _formatRupiah(rows[i].mechanicShare),
                  _formatRupiah(rows[i].workshopShare),
                ],
            ],
          ),
          pw.SizedBox(height: 16),

          // Kartu Ringkasan Total
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: carbon,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'TOTAL GAJI MEKANIK (80%)',
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: PdfColor.fromInt(0xFFA39B8B),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      _formatRupiah(totalMechanicShare),
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'TOTAL JASA: ${_formatRupiah(totalFee)}',
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'BENGKEL (20%): ${_formatRupiah(totalWorkshopShare)}',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: orange,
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

    return doc.save();
  }

  static pw.Widget _metaColumn(
    String label,
    String value,
    PdfColor valueColor,
    PdfColor labelColor,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
            color: labelColor,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 9.5,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  static const MethodChannel _pdfChannel = MethodChannel(
    'com.gajiin/pdf_saver',
  );

  /// Menentukan direktori penyimpanan lokal untuk platform non-Android.
  static Future<Directory> _resolveLocalDirectory() async {
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) return downloadsDir;
    }
    return getApplicationDocumentsDirectory();
  }

  /// Membuat dokumen PDF dan menyimpannya ke file lokal.
  /// Pada Android, disimpan langsung ke folder publik Download melalui
  /// MediaStore agar langsung muncul di aplikasi Files (Downloads / Recent).
  static Future<SavedPdfResult> saveReportToLocalFile({
    required String period,
    required List<OwnerMechanicReportRow> rows,
    required int totalFee,
    required int totalMechanicShare,
    required int totalWorkshopShare,
    required int totalServices,
    Directory? targetDirectory,
    DateTime? generatedAt,
  }) async {
    final bytes = await generateReportPdfBytes(
      period: period,
      rows: rows,
      totalFee: totalFee,
      totalMechanicShare: totalMechanicShare,
      totalWorkshopShare: totalWorkshopShare,
      totalServices: totalServices,
      generatedAt: generatedAt,
    );
    final fileName = buildFileName(period);

    if (targetDirectory == null && Platform.isAndroid) {
      final savedLocation = await _pdfChannel.invokeMethod<String>(
        'savePdfToDownloads',
        {'fileName': fileName, 'bytes': bytes},
      );
      if (savedLocation == null || savedLocation.isEmpty) {
        throw const FileSystemException(
          'Gagal menyimpan file PDF ke folder Download Android.',
        );
      }
      return SavedPdfResult(
        fileName: fileName,
        displayPath: savedLocation,
      );
    }

    final dir = targetDirectory ?? await _resolveLocalDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return SavedPdfResult(
      fileName: fileName,
      displayPath: file.path,
      file: file,
    );
  }
}
