// The two question banks as one Excel file to read (a sheet each), right to
// left, the correct answer in its own column. Reading only: edits in Excel
// do not come back to the game.
// Needs exceljs (npm install exceljs in a scratch folder; pass its
// node_modules folder). Usage:
//   node tools/export_banks_excel.cjs <exceljs-folder> <out.xlsx>
const fs = require('node:fs');
const path = require('node:path');
const ExcelJS = require(path.join(process.argv[2], 'exceljs'));
const out = process.argv[3];

(async () => {
  const book = new ExcelJS.Workbook();
  for (const [title, file] of [['الصغار', 'children_questions'], ['الكبار', 'adults_questions']]) {
    const bank = JSON.parse(fs.readFileSync(path.join(__dirname, `../data/${file}.json`), 'utf8'));
    const sheet = book.addWorksheet(title, {views: [{rightToLeft: true, state: 'frozen', ySplit: 1}]});
    sheet.columns = [
      {header: 'الرقم', key: 'id', width: 8},
      {header: 'الفئة', key: 'category', width: 16},
      {header: 'المستوى', key: 'level', width: 9},
      {header: 'السؤال', key: 'question', width: 50},
      {header: 'الجواب الصحيح', key: 'answer', width: 22},
      {header: 'خيار ١', key: 'o1', width: 18},
      {header: 'خيار ٢', key: 'o2', width: 18},
      {header: 'خيار ٣', key: 'o3', width: 18},
      {header: 'خيار ٤', key: 'o4', width: 18},
      {header: 'صورة', key: 'image', width: 30},
      {header: 'الشرح', key: 'explanation', width: 50},
    ];
    for (const q of bank) {
      const o = q.options || [];
      sheet.addRow({
        id: q.id, category: q.category, level: q.level, question: q.question,
        answer: o[q.correctOptionIndex], o1: o[0], o2: o[1], o3: o[2], o4: o[3],
        image: q.flagUrl || '', explanation: q.explanation || '',
      });
    }
    sheet.getRow(1).font = {bold: true};
    sheet.getRow(1).fill = {type: 'pattern', pattern: 'solid', fgColor: {argb: 'FFF3E2B8'}};
    sheet.getColumn('answer').font = {bold: true, color: {argb: 'FF1E7B34'}};
    sheet.autoFilter = {from: 'A1', to: 'K1'};
    for (const key of ['question', 'explanation']) sheet.getColumn(key).alignment = {wrapText: true, vertical: 'top'};
    console.log(title, bank.length);
  }
  await book.xlsx.writeFile(out);
  console.log(out);
})();
