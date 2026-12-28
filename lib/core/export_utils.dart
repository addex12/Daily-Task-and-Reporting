import 'dart:convert';
import 'dart:typed_data';

class ZipStoreWriter {
  final List<_ZipEntry> _entries = [];

  void addFile(String name, List<int> data, {bool store = true}) {
    _entries.add(_ZipEntry(name, Uint8List.fromList(data), store));
  }

  Uint8List build() {
    final local = BytesBuilder();
    final central = BytesBuilder();
    int offset = 0;
    final now = DateTime.now();
    final dosTime = ((now.hour & 0x1f) << 11) | ((now.minute & 0x3f) << 5) | ((now.second ~/ 2) & 0x1f);
    final dosDate = (((now.year - 1980) & 0x7f) << 9) | ((now.month & 0x0f) << 5) | (now.day & 0x1f);

    for (final e in _entries) {
      final nameBytes = utf8.encode(e.name);
      final data = e.data;
      final crc = _crc32(data);
      final method = 0; // STORE
      final lh = ByteData(30);
      lh.setUint32(0, 0x04034b50, Endian.little);
      lh.setUint16(4, 20, Endian.little);
      lh.setUint16(6, 0, Endian.little);
      lh.setUint16(8, method, Endian.little);
      lh.setUint16(10, dosTime, Endian.little);
      lh.setUint16(12, dosDate, Endian.little);
      lh.setUint32(14, crc, Endian.little);
      lh.setUint32(18, data.length, Endian.little);
      lh.setUint32(22, data.length, Endian.little);
      lh.setUint16(26, nameBytes.length, Endian.little);
      lh.setUint16(28, 0, Endian.little);

      local.add(lh.buffer.asUint8List());
      local.add(nameBytes);
      local.add(data);

      final ch = ByteData(46);
      ch.setUint32(0, 0x02014b50, Endian.little);
      ch.setUint16(4, 20, Endian.little);
      ch.setUint16(6, 20, Endian.little);
      ch.setUint16(8, 0, Endian.little);
      ch.setUint16(10, method, Endian.little);
      ch.setUint16(12, dosTime, Endian.little);
      ch.setUint16(14, dosDate, Endian.little);
      ch.setUint32(16, crc, Endian.little);
      ch.setUint32(20, data.length, Endian.little);
      ch.setUint32(24, data.length, Endian.little);
      ch.setUint16(28, nameBytes.length, Endian.little);
      ch.setUint32(42, offset, Endian.little);

      central.add(ch.buffer.asUint8List());
      central.add(nameBytes);
      offset += 30 + nameBytes.length + data.length;
    }

    final centralBytes = central.toBytes();
    final localBytes = local.toBytes();
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054b50, Endian.little);
    eocd.setUint16(8, _entries.length, Endian.little);
    eocd.setUint16(10, _entries.length, Endian.little);
    eocd.setUint32(12, centralBytes.length, Endian.little);
    eocd.setUint32(16, localBytes.length, Endian.little);

    final out = BytesBuilder();
    out.add(localBytes);
    out.add(centralBytes);
    out.add(eocd.buffer.asUint8List());
    return out.toBytes();
  }

  static int _crc32(Uint8List u8) {
    final table = List<int>.generate(256, (i) {
      int c = i;
      for (int k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xedb88320 ^ (c >> 1)) : (c >> 1);
      }
      return c;
    });
    int crc = 0xffffffff;
    for (final b in u8) {
      crc = (crc >> 8) ^ table[(crc ^ b) & 0xff];
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }
}

class _ZipEntry {
  _ZipEntry(this.name, this.data, this.store);
  final String name;
  final Uint8List data;
  final bool store;
}

String xmlEsc(Object? v) => (v ?? '')
    .toString()
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String csvCell(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';

// ---------------- DOCX ----------------
Uint8List buildDocxBytes({
  required String title,
  required String scopeLine,
  required String healthLine,
  required List<List<String>> summaryRows,
  required List<Map<String, dynamic>> narrativeSections,
  required List<List<String>> campusRows,
  required List<List<String>> deptRows,
  required List<List<String>> staffRows,
  required List<List<String>> bottleneckRows,
  required List<List<String>> signOffRows,
  required List<MapEntry<String, Uint8List>> chartImages,
}) {
  String p(String text, {bool bold = false, int size = 20}) =>
      '<w:p><w:r><w:rPr>${bold ? '<w:b/>' : ''}<w:sz w:val="$size"/></w:rPr><w:t xml:space="preserve">${xmlEsc(text)}</w:t></w:r></w:p>';

  String table(List<String> headers, List<List<String>> rows) {
    final sb = StringBuffer();
    sb.write('<w:tbl><w:tblPr><w:tblBorders>');
    for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) {
      sb.write('<w:$side w:val="single" w:sz="4" w:color="CBD5E1"/>');
    }
    sb.write('</w:tblBorders></w:tblPr>');
    sb.write('<w:tr>${headers.map((h) => '<w:tc><w:tcPr><w:shd w:fill="E2E8F0"/></w:tcPr>${p(h, bold: true, size: 18)}</w:tc>').join()}</w:tr>');
    if (rows.isEmpty) rows = [List.generate(headers.length, (_) => '—')];
    for (final r in rows) {
      sb.write('<w:tr>${r.map((c) => '<w:tc>${p(c, size: 16)}</w:tc>').join()}</w:tr>');
    }
    sb.write('</w:tbl>');
    sb.write(p('', size: 16));
    return sb.toString();
  }

  final rels = StringBuffer();
  final media = <MapEntry<String, Uint8List>>[];
  final imagesXml = StringBuffer();
  for (int i = 0; i < chartImages.length; i++) {
    final entry = chartImages[i];
    final name = 'image${i + 1}.png';
    media.add(MapEntry('word/media/$name', entry.value));
    final rId = 'rIdImg${i + 1}';
    rels.write('<Relationship Id="$rId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/$name"/>');
    imagesXml.write(p(entry.key, bold: true, size: 22));
    imagesXml.write('<w:p><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="5486400" cy="2743200"/><wp:docPr id="${i + 1}" name="Chart ${i + 1}"/><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="${i + 1}" name="$name"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="5486400" cy="2743200"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>');
  }

  final body = StringBuffer();
  body.write(p(title, bold: true, size: 34));
  body.write(p(scopeLine, size: 18));
  body.write(p(healthLine, bold: true, size: 22));
  body.write(p('KPI Summary', bold: true, size: 24));
  body.write(table(['Metric', 'Value'], summaryRows));
  body.write(imagesXml);
  for (final sec in narrativeSections) {
    body.write(p((sec['title'] ?? '').toString(), bold: true, size: 26));
    for (final b in (sec['body'] as List? ?? [])) {
      body.write(p(b.toString(), size: 18));
    }
    for (final b in (sec['bullets'] as List? ?? [])) {
      body.write(p('• ${b.toString()}', size: 18));
    }
  }
  body.write(p('Campus breakdown', bold: true, size: 24));
  body.write(table(['Campus', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], campusRows));
  body.write(p('Department breakdown', bold: true, size: 24));
  body.write(table(['Department', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], deptRows));
  body.write(p('Staff performance', bold: true, size: 24));
  body.write(table(['Staff', 'Campus', 'Dept', 'Assigned', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Reports', 'Score'], staffRows));
  if (bottleneckRows.isNotEmpty) {
    body.write(p('Top bottlenecks / risk register', bold: true, size: 24));
    body.write(table(['Type', 'Task', 'Assignee', 'Priority', 'Due', 'Days overdue'], bottleneckRows));
  }
  body.write(p('Governance & Sign-off', bold: true, size: 24));
  body.write(table(['Field', 'Value'], signOffRows));

  final documentXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"/></w:sectPr></w:body></w:document>';

  const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>';
  const rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>';
  final docRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>';

  final zip = ZipStoreWriter();
  zip.addFile('[Content_Types].xml', utf8.encode(contentTypes));
  zip.addFile('_rels/.rels', utf8.encode(rootRels));
  zip.addFile('word/document.xml', utf8.encode(documentXml));
  zip.addFile('word/_rels/document.xml.rels', utf8.encode(docRels));
  for (final m in media) {
    zip.addFile(m.key, m.value);
  }
  return zip.build();
}

// ---------------- ODT ----------------
Uint8List buildOdtBytes({
  required String title,
  required String scopeLine,
  required String healthLine,
  required List<List<String>> summaryRows,
  required List<Map<String, dynamic>> narrativeSections,
  required List<List<String>> campusRows,
  required List<List<String>> deptRows,
  required List<List<String>> staffRows,
  required List<List<String>> signOffRows,
  required List<MapEntry<String, Uint8List>> chartImages,
}) {
  String p(String t) => '<text:p>${xmlEsc(t)}</text:p>';
  String h(String t) => '<text:h text:outline-level="2">${xmlEsc(t)}</text:h>';
  String tbl(List<String> headers, List<List<String>> rows) {
    final sb = StringBuffer('<table:table table:name="Table">');
    for (int i = 0; i < headers.length; i++) {
      sb.write('<table:table-column table:number-columns-repeated="1"/>');
    }
    sb.write('<table:table-row>${headers.map((h) => '<table:table-cell office:value-type="string"><text:p><text:span text:style-name="Strong">${xmlEsc(h)}</text:span></text:p></table:table-cell>').join()}</table:table-row>');
    if (rows.isEmpty) rows = [List.generate(headers.length, (_) => '—')];
    for (final r in rows) {
      sb.write('<table:table-row>${r.map((c) => '<table:table-cell office:value-type="string"><text:p>${xmlEsc(c)}</text:p></table:table-cell>').join()}</table:table-row>');
    }
    sb.write('</table:table><text:p/>');
    return sb.toString();
  }

  final pics = <MapEntry<String, Uint8List>>[];
  final imgs = StringBuffer();
  for (int i = 0; i < chartImages.length; i++) {
    final name = 'img${i + 1}.png';
    pics.add(MapEntry('Pictures/$name', chartImages[i].value));
    imgs.write(h(chartImages[i].key));
    imgs.write('<text:p><draw:frame draw:name="$name" text:anchor-type="as-char" svg:width="16cm" svg:height="8cm" draw:z-index="0"><draw:image xlink:href="Pictures/$name" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"/></draw:frame></text:p>');
  }

  final content = StringBuffer();
  content.write('<text:h text:outline-level="1">${xmlEsc(title)}</text:h>');
  content.write(p(scopeLine));
  content.write(p(healthLine));
  content.write(tbl(['Metric', 'Value'], summaryRows));
  content.write(imgs);
  for (final sec in narrativeSections) {
    content.write(h((sec['title'] ?? '').toString()));
    for (final b in (sec['body'] as List? ?? [])) {
      content.write(p(b.toString()));
    }
    for (final b in (sec['bullets'] as List? ?? [])) {
      content.write('<text:list><text:list-item>${p(b.toString())}</text:list-item></text:list>');
    }
  }
  content.write(h('Campus breakdown'));
  content.write(tbl(['Campus', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], campusRows));
  content.write(h('Department breakdown'));
  content.write(tbl(['Department', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], deptRows));
  content.write(h('Staff performance'));
  content.write(tbl(['Staff', 'Campus', 'Assigned', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Reports', 'Score'], staffRows));
  content.write(h('Governance & Sign-off'));
  content.write(tbl(['Field', 'Value'], signOffRows));

  final contentXml = '<?xml version="1.0" encoding="UTF-8"?>'
      '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" xmlns:xlink="http://www.w3.org/1999/xlink" office:version="1.2"><office:body><office:text>$content</office:text></office:body></office:document-content>';
  final stylesXml = '<?xml version="1.0" encoding="UTF-8"?><office:document-styles xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" office:version="1.2"><office:styles/></office:document-styles>';
  final manifest = '<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2">'
      '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.text"/>'
      '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
      '<manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>'
      '${pics.map((e) => '<manifest:file-entry manifest:full-path="${e.key}" manifest:media-type="image/png"/>').join()}'
      '</manifest:manifest>';

  final zip = ZipStoreWriter();
  zip.addFile('mimetype', utf8.encode('application/vnd.oasis.opendocument.text'));
  zip.addFile('META-INF/manifest.xml', utf8.encode(manifest));
  zip.addFile('content.xml', utf8.encode(contentXml));
  zip.addFile('styles.xml', utf8.encode(stylesXml));
  for (final p in pics) {
    zip.addFile(p.key, p.value);
  }
  return zip.build();
}

// ---------------- XLSX (minimal OOXML) ----------------
String _colName(int index) {
  String s = '';
  int n = index;
  while (true) {
    s = String.fromCharCode(65 + (n % 26)) + s;
    n = n ~/ 26 - 1;
    if (n < 0) break;
  }
  return s;
}

String _sheetXml(List<List<dynamic>> rows) {
  final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
  sb.write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
  for (int r = 0; r < rows.length; r++) {
    sb.write('<row r="${r + 1}">');
    final row = rows[r];
    for (int c = 0; c < row.length; c++) {
      final cellRef = '${_colName(c)}${r + 1}';
      final val = row[c] ?? '';
      if (val is num) {
        sb.write('<c r="$cellRef"><v>$val</v></c>');
      } else {
        sb.write('<c r="$cellRef" t="inlineStr"><is><t xml:space="preserve">${xmlEsc(val)}</t></is></c>');
      }
    }
    sb.write('</row>');
  }
  sb.write('</sheetData></worksheet>');
  return sb.toString();
}

Uint8List buildXlsxBytes(Map<String, List<List<dynamic>>> sheets) {
  final names = sheets.keys.toList();
  final zip = ZipStoreWriter();
  final ct = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
  ct.write('<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">');
  ct.write('<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>');
  ct.write('<Default Extension="xml" ContentType="application/xml"/>');
  ct.write('<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>');
  for (int i = 0; i < names.length; i++) {
    ct.write('<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
  }
  ct.write('</Types>');
  zip.addFile('[Content_Types].xml', utf8.encode(ct.toString()));

  zip.addFile('_rels/.rels', utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>'));

  final wb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>');
  final wbRels = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  for (int i = 0; i < names.length; i++) {
    wb.write('<sheet name="${xmlEsc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
    wbRels.write('<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>');
    zip.addFile('xl/worksheets/sheet${i + 1}.xml', utf8.encode(_sheetXml(sheets[names[i]]!)));
  }
  wb.write('</sheets></workbook>');
  wbRels.write('</Relationships>');
  zip.addFile('xl/workbook.xml', utf8.encode(wb.toString()));
  zip.addFile('xl/_rels/workbook.xml.rels', utf8.encode(wbRels.toString()));
  return zip.build();
}

String buildStandaloneHtmlReport({
  required String title,
  required String scopeLine,
  required String healthLine,
  required List<List<String>> summaryRows,
  required List<Map<String, dynamic>> narrativeSections,
  required List<List<String>> campusRows,
  required List<List<String>> deptRows,
  required List<List<String>> staffRows,
  required List<List<String>> bottleneckRows,
  required List<List<String>> signOffRows,
  required List<MapEntry<String, Uint8List>> chartImages,
  bool forPrint = false,
}) {
  final sb = StringBuffer('<!doctype html><html><head><meta charset="utf-8"><title>${xmlEsc(title)}</title>');
  sb.write('<style>body{font-family:Inter,Arial,sans-serif;padding:20px;color:#0f172a;}h1{font-size:22px;}h2{font-size:15px;margin-top:20px;color:#1d4ed8;}table{border-collapse:collapse;width:100%;font-size:10px;margin-top:8px;}th,td{border:1px solid #cbd5e1;padding:4px;text-align:left;}th{background:#f1f5f9;}img{max-width:100%;max-height:260px;border:1px solid #e2e8f0;border-radius:8px;margin:6px 0;}@media print{.no-print{display:none;}}</style></head><body>');
  if (forPrint) sb.write('<button class="no-print" onclick="window.print()">Print / Save PDF</button>');
  sb.write('<h1>${xmlEsc(title)}</h1><p>${xmlEsc(scopeLine)}</p><p><b>${xmlEsc(healthLine)}</b></p>');
  sb.write('<table><tr><th>Metric</th><th>Value</th></tr>${summaryRows.map((r) => '<tr><td>${xmlEsc(r[0])}</td><td>${xmlEsc(r[1])}</td></tr>').join()}</table>');
  for (final img in chartImages) {
    sb.write('<h2>${xmlEsc(img.key)}</h2><img src="data:image/png;base64,${base64Encode(img.value)}"/>');
  }
  for (final sec in narrativeSections) {
    sb.write('<h2>${xmlEsc(sec['title'] ?? '')}</h2>');
    for (final b in (sec['body'] as List? ?? [])) {
      sb.write('<p>${xmlEsc(b)}</p>');
    }
    if ((sec['bullets'] as List? ?? []).isNotEmpty) {
      sb.write('<ul>${(sec['bullets'] as List).map((b) => '<li>${xmlEsc(b)}</li>').join()}</ul>');
    }
  }
  void addTable(String heading, List<String> headers, List<List<String>> rows) {
    sb.write('<h2>$heading</h2><table><tr>${headers.map((h) => '<th>$h</th>').join()}</tr>');
    for (final r in rows) {
      sb.write('<tr>${r.map((c) => '<td>${xmlEsc(c)}</td>').join()}</tr>');
    }
    sb.write('</table>');
  }
  addTable('Campus breakdown', ['Campus', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], campusRows);
  addTable('Department breakdown', ['Department', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], deptRows);
  addTable('Staff performance', ['Staff', 'Campus', 'Dept', 'Assigned', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Reports', 'Score'], staffRows);
  if (bottleneckRows.isNotEmpty) {
    addTable('Top bottlenecks / risk register', ['Type', 'Task', 'Assignee', 'Priority', 'Due', 'Days overdue'], bottleneckRows);
  }
  addTable('Governance & Sign-off', ['Field', 'Value'], signOffRows);
  if (forPrint) sb.write('<script>window.onload=function(){setTimeout(function(){window.print();},350);}</script>');
  sb.write('</body></html>');
  return sb.toString();
}
