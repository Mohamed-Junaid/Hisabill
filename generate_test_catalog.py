import os
import csv
import barcode
from barcode.writer import ImageWriter
from PIL import Image
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter

from reportlab.lib.pagesizes import A4
from reportlab.platypus import SimpleDocTemplate, Table, TableStyle, Paragraph, Spacer, Image as RLImage, PageBreak, KeepTogether
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib import colors

# Directories
BASE_DIR = "/Users/apple/Documents/billing_app/flutter_billing_app"
TEST_DATA_DIR = os.path.join(BASE_DIR, "test_data")
BARCODE_IMG_DIR = os.path.join(TEST_DATA_DIR, "barcode_images")
ARTIFACT_DIR = "/Users/apple/.gemini/antigravity/brain/75c8cf74-294b-42d5-80ca-2595a8f7da63"

os.makedirs(TEST_DATA_DIR, exist_ok=True)
os.makedirs(BARCODE_IMG_DIR, exist_ok=True)

# 20 Realistic Test Products
PRODUCTS = [
    {"id": 1, "name": "Mineral Water 500ml", "barcode": "629100100101", "price": 1.00, "category": "Beverages"},
    {"id": 2, "name": "Coca-Cola Can 330ml", "barcode": "5449000000996", "price": 2.50, "category": "Beverages"},
    {"id": 3, "name": "Pepsi Can 330ml", "barcode": "012000000133", "price": 2.50, "category": "Beverages"},
    {"id": 4, "name": "Red Bull Energy Drink 250ml", "barcode": "9002490100070", "price": 11.50, "category": "Beverages"},
    {"id": 5, "name": "Almarai Fresh Milk 1L", "barcode": "6281007000124", "price": 6.00, "category": "Dairy"},
    {"id": 6, "name": "Fresh Orange Juice 300ml", "barcode": "6291100200305", "price": 7.50, "category": "Beverages"},
    {"id": 7, "name": "Lay's Classic Salted Chips 40g", "barcode": "6291003001012", "price": 3.00, "category": "Snacks"},
    {"id": 8, "name": "Doritos Nacho Cheese 45g", "barcode": "6291003002026", "price": 3.50, "category": "Snacks"},
    {"id": 9, "name": "Pringles Original 165g", "barcode": "5053990101573", "price": 9.50, "category": "Snacks"},
    {"id": 10, "name": "KitKat 4-Finger Chocolate 41.5g", "barcode": "7613035398205", "price": 3.00, "category": "Chocolates"},
    {"id": 11, "name": "Snickers Chocolate Bar 50g", "barcode": "5000159461122", "price": 3.50, "category": "Chocolates"},
    {"id": 12, "name": "Oreo Original Biscuits 120g", "barcode": "7622210449283", "price": 4.50, "category": "Snacks"},
    {"id": 13, "name": "Nutella Hazelnut Spread 350g", "barcode": "8000500179836", "price": 16.00, "category": "Pantry"},
    {"id": 14, "name": "Nescafé Classic Coffee 100g", "barcode": "7613031580109", "price": 14.50, "category": "Pantry"},
    {"id": 15, "name": "Lipton Yellow Label Tea 100s", "barcode": "6291005001150", "price": 18.00, "category": "Pantry"},
    {"id": 16, "name": "Kellogg's Corn Flakes 375g", "barcode": "5000127000520", "price": 15.00, "category": "Pantry"},
    {"id": 17, "name": "Club Sandwich Special", "barcode": "8901030000011", "price": 12.00, "category": "Cafeteria"},
    {"id": 18, "name": "Chicken Shawarma Roll", "barcode": "8901030000028", "price": 8.50, "category": "Cafeteria"},
    {"id": 19, "name": "Cheese Burger Combo", "barcode": "8901030000035", "price": 18.00, "category": "Cafeteria"},
    {"id": 20, "name": "Karak Chai Jumbo", "barcode": "8901030000059", "price": 2.00, "category": "Cafeteria"},
]

def generate_barcode_images():
    print("Generating barcode images...")
    barcode_class = barcode.get_barcode_class('code128')
    image_paths = {}

    for item in PRODUCTS:
        clean_name = "".join(c if c.isalnum() else "_" for c in item["name"].lower())
        clean_name = "_".join(filter(None, clean_name.split("_")))
        filename = f"{item['id']:02d}_{clean_name}"
        full_filepath = os.path.join(BARCODE_IMG_DIR, filename)

        bc = barcode_class(item["barcode"], writer=ImageWriter())
        saved_path = bc.save(
            full_filepath,
            options={
                'module_width': 0.38,
                'module_height': 15.0,
                'dpi': 300,
                'font_size': 9,
                'text_distance': 3.0,
                'quiet_zone': 2.5,
            }
        )
        image_paths[item["id"]] = saved_path
        print(f"  [+] {item['name']} -> {saved_path}")

    return image_paths

def generate_csv():
    csv_path = os.path.join(TEST_DATA_DIR, "products_inventory.csv")
    print(f"Generating CSV at {csv_path}...")
    with open(csv_path, mode="w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["Name", "Barcode", "Price", "Category"])
        for item in PRODUCTS:
            writer.writerow([item["name"], item["barcode"], f"{item['price']:.2f}", item["category"]])
    
    # Also copy to artifacts dir
    with open(os.path.join(ARTIFACT_DIR, "products_inventory.csv"), mode="w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["Name", "Barcode", "Price", "Category"])
        for item in PRODUCTS:
            writer.writerow([item["name"], item["barcode"], f"{item['price']:.2f}", item["category"]])
            
    print("  [OK] CSV generated successfully.")
    return csv_path

def generate_excel():
    excel_path = os.path.join(TEST_DATA_DIR, "products_inventory.xlsx")
    print(f"Generating Excel at {excel_path}...")
    
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = "Price List & Inventory"
    ws.views.sheetView[0].showGridLines = True

    # Styling constants
    teal_dark = "00966D"
    teal_light = "E6F4F1"
    zebra_gray = "F8FAFC"
    border_color = "CBD5E1"
    
    header_fill = PatternFill(start_color=teal_dark, end_color=teal_dark, fill_type="solid")
    header_font = Font(name="Arial", size=11, bold=True, color="FFFFFF")
    
    zebra_fill = PatternFill(start_color=zebra_gray, end_color=zebra_gray, fill_type="solid")
    white_fill = PatternFill(start_color="FFFFFF", end_color="FFFFFF", fill_type="solid")
    
    thin_border = Border(
        left=Side(style='thin', color=border_color),
        right=Side(style='thin', color=border_color),
        top=Side(style='thin', color=border_color),
        bottom=Side(style='thin', color=border_color)
    )

    # Title row
    ws.merge_cells("A1:E1")
    title_cell = ws["A1"]
    title_cell.value = "STOREPULSE POS • PRODUCT INVENTORY & BARCODE PRICE LIST"
    title_cell.font = Font(name="Arial", size=14, bold=True, color=teal_dark)
    title_cell.alignment = Alignment(horizontal="center", vertical="center")
    ws.row_dimensions[1].height = 36

    # Subtitle row
    ws.merge_cells("A2:E2")
    sub_cell = ws["A2"]
    sub_cell.value = "Test dataset for Bulk CSV/Excel Import, Barcode Scanning, and POS Billing"
    sub_cell.font = Font(name="Arial", size=10, italic=True, color="64748B")
    sub_cell.alignment = Alignment(horizontal="center", vertical="center")
    ws.row_dimensions[2].height = 20

    # Headers
    headers = ["#", "Product Name", "Barcode", "Price", "Category"]
    ws.append([]) # row 3 is blank spacer
    ws.row_dimensions[3].height = 8

    ws.append(headers) # row 4
    ws.row_dimensions[4].height = 28
    
    for col_num, _ in enumerate(headers, 1):
        cell = ws.cell(row=4, column=col_num)
        cell.fill = header_fill
        cell.font = header_font
        cell.alignment = Alignment(horizontal="center", vertical="center")
        cell.border = thin_border

    # Data Rows
    for idx, item in enumerate(PRODUCTS, 1):
        row_num = 4 + idx
        ws.row_dimensions[row_num].height = 22
        fill = zebra_fill if idx % 2 == 0 else white_fill
        
        row_data = [
            idx,
            item["name"],
            str(item["barcode"]),
            item["price"],
            item["category"]
        ]
        ws.append(row_data)

        # Apply formatting to row cells
        c_num = ws.cell(row=row_num, column=1)
        c_num.alignment = Alignment(horizontal="center", vertical="center")
        c_num.fill = fill
        c_num.border = thin_border
        c_num.font = Font(name="Arial", size=10)

        c_name = ws.cell(row=row_num, column=2)
        c_name.alignment = Alignment(horizontal="left", vertical="center")
        c_name.fill = fill
        c_name.border = thin_border
        c_name.font = Font(name="Arial", size=10, bold=True)

        c_code = ws.cell(row=row_num, column=3)
        c_code.alignment = Alignment(horizontal="center", vertical="center")
        c_code.fill = fill
        c_code.border = thin_border
        c_code.number_format = '@'  # Force text format so 13-digit numbers don't turn into scientific notation
        c_code.font = Font(name="Courier New", size=11, bold=True)

        c_price = ws.cell(row=row_num, column=4)
        c_price.alignment = Alignment(horizontal="right", vertical="center")
        c_price.fill = fill
        c_price.border = thin_border
        c_price.number_format = '#,##0.00'
        c_price.font = Font(name="Arial", size=10, bold=True, color="0F172A")

        c_cat = ws.cell(row=row_num, column=5)
        c_cat.alignment = Alignment(horizontal="center", vertical="center")
        c_cat.fill = fill
        c_cat.border = thin_border
        c_cat.font = Font(name="Arial", size=10, color="475569")

    # Summary Row
    summary_row = 5 + len(PRODUCTS)
    ws.row_dimensions[summary_row].height = 26
    ws.cell(row=summary_row, column=1).value = ""
    ws.cell(row=summary_row, column=2).value = "TOTAL PRODUCTS: 20"
    ws.cell(row=summary_row, column=2).font = Font(name="Arial", size=10, bold=True, color=teal_dark)
    ws.cell(row=summary_row, column=2).alignment = Alignment(horizontal="left", vertical="center")

    ws.cell(row=summary_row, column=3).value = "AVERAGE PRICE:"
    ws.cell(row=summary_row, column=3).font = Font(name="Arial", size=10, bold=True, color="64748B")
    ws.cell(row=summary_row, column=3).alignment = Alignment(horizontal="right", vertical="center")

    avg_cell = ws.cell(row=summary_row, column=4)
    avg_cell.value = f"=AVERAGE(D5:D{summary_row-1})"
    avg_cell.font = Font(name="Arial", size=11, bold=True, color=teal_dark)
    avg_cell.alignment = Alignment(horizontal="right", vertical="center")
    avg_cell.number_format = '#,##0.00'

    ws.cell(row=summary_row, column=5).value = ""

    for col in range(1, 6):
        c = ws.cell(row=summary_row, column=col)
        c.fill = PatternFill(start_color=teal_light, end_color=teal_light, fill_type="solid")
        c.border = thin_border

    # Adjust column widths
    column_widths = {
        "A": 8,   # #
        "B": 35,  # Name
        "C": 22,  # Barcode
        "D": 14,  # Price
        "E": 18,  # Category
    }
    for col_letter, width in column_widths.items():
        ws.column_dimensions[col_letter].width = width

    wb.save(excel_path)
    wb.save(os.path.join(ARTIFACT_DIR, "products_inventory.xlsx"))
    print("  [OK] Excel generated successfully.")
    return excel_path

def generate_pdf(image_paths):
    pdf_path = os.path.join(TEST_DATA_DIR, "barcodes_price_list.pdf")
    print(f"Generating PDF at {pdf_path}...")
    
    doc = SimpleDocTemplate(
        pdf_path,
        pagesize=A4,
        leftMargin=36,
        rightMargin=36,
        topMargin=32,
        bottomMargin=32
    )

    styles = getSampleStyleSheet()

    # Custom styles
    title_style = ParagraphStyle(
        'DocTitle',
        parent=styles['Normal'],
        fontName='Helvetica-Bold',
        fontSize=18,
        leading=22,
        textColor=colors.HexColor('#00966D'),
        alignment=1, # Center
        spaceAfter=4
    )

    subtitle_style = ParagraphStyle(
        'DocSub',
        parent=styles['Normal'],
        fontName='Helvetica',
        fontSize=10,
        leading=13,
        textColor=colors.HexColor('#64748B'),
        alignment=1,
        spaceAfter=14
    )

    item_name_style = ParagraphStyle(
        'ItemName',
        parent=styles['Normal'],
        fontName='Helvetica-Bold',
        fontSize=10.5,
        leading=13,
        textColor=colors.HexColor('#0F172A')
    )

    category_badge_style = ParagraphStyle(
        'CategoryBadge',
        parent=styles['Normal'],
        fontName='Helvetica',
        fontSize=8,
        leading=10,
        textColor=colors.HexColor('#00966D')
    )

    price_style = ParagraphStyle(
        'ItemPrice',
        parent=styles['Normal'],
        fontName='Helvetica-Bold',
        fontSize=12,
        leading=14,
        textColor=colors.HexColor('#0F172A'),
        alignment=1 # Center
    )

    barcode_text_style = ParagraphStyle(
        'BarcodeText',
        parent=styles['Normal'],
        fontName='Courier-Bold',
        fontSize=8.5,
        leading=10,
        textColor=colors.HexColor('#475569'),
        alignment=1
    )

    test_box_style = ParagraphStyle(
        'TestBox',
        parent=styles['Normal'],
        fontName='Helvetica',
        fontSize=8,
        leading=10,
        textColor=colors.HexColor('#94A3B8'),
        alignment=1
    )

    story = []

    def make_header_banner(page_title):
        banner_data = [
            [
                Paragraph("<b>StorePulse POS</b>", ParagraphStyle('BTitle', fontName='Helvetica-Bold', fontSize=14, textColor=colors.white)),
                Paragraph(page_title, ParagraphStyle('BSub', fontName='Helvetica-Bold', fontSize=10, textColor=colors.HexColor('#00F5A0'), alignment=2))
            ],
            [
                Paragraph("Barcode & Price Test Catalog • Ready for Mobile Camera Scanning", ParagraphStyle('BNote', fontName='Helvetica', fontSize=8.5, textColor=colors.white)),
                Paragraph("20 Items • A4 Test Sheet", ParagraphStyle('BDate', fontName='Helvetica', fontSize=8.5, textColor=colors.white, alignment=2))
            ]
        ]
        t = Table(banner_data, colWidths=[340, 183])
        t.setStyle(TableStyle([
            ('BACKGROUND', (0,0), (-1,-1), colors.HexColor('#00966D')),
            ('PADDING', (0,0), (-1,-1), 8),
            ('BOTTOMPADDING', (0,0), (-1,-1), 6),
            ('TOPPADDING', (0,0), (-1,-1), 6),
            ('VALIGN', (0,0), (-1,-1), 'MIDDLE'),
        ]))
        return t

    # Split into 2 pages: 10 items per page
    pages_items = [PRODUCTS[0:10], PRODUCTS[10:20]]

    col_widths = [26, 155, 62, 210, 70]

    for page_idx, page_items in enumerate(pages_items):
        page_label = f"Page {page_idx + 1} of 2 (Items #{page_items[0]['id']} - #{page_items[-1]['id']})"
        story.append(make_header_banner(page_label))
        story.append(Spacer(1, 10))

        # Table header
        table_data = [[
            Paragraph("<b>#</b>", ParagraphStyle('THC', fontName='Helvetica-Bold', fontSize=9, textColor=colors.HexColor('#475569'), alignment=1)),
            Paragraph("<b>Product Details</b>", ParagraphStyle('THL', fontName='Helvetica-Bold', fontSize=9, textColor=colors.HexColor('#475569'))),
            Paragraph("<b>Price</b>", ParagraphStyle('THP', fontName='Helvetica-Bold', fontSize=9, textColor=colors.HexColor('#475569'), alignment=1)),
            Paragraph("<b>Scannable Barcode</b>", ParagraphStyle('THB', fontName='Helvetica-Bold', fontSize=9, textColor=colors.HexColor('#475569'), alignment=1)),
            Paragraph("<b>Test Status</b>", ParagraphStyle('THT', fontName='Helvetica-Bold', fontSize=9, textColor=colors.HexColor('#475569'), alignment=1)),
        ]]

        for item in page_items:
            img_path = image_paths[item["id"]]
            # Barcode image scaled
            bc_img = RLImage(img_path, width=195, height=48)
            
            product_cell = [
                Paragraph(item["name"], item_name_style),
                Spacer(1, 2),
                Paragraph(f"CATEGORY: <b>{item['category'].upper()}</b>", category_badge_style)
            ]
            
            price_cell = [
                Paragraph(f"${item['price']:.2f}", price_style)
            ]

            barcode_cell = [
                bc_img
            ]

            test_cell = [
                Paragraph("<font size=14>&#9633;</font><br/><font size=7>TESTED</font>", test_box_style)
            ]

            table_data.append([
                Paragraph(f"<b>{item['id']}</b>", ParagraphStyle('RowID', fontName='Helvetica-Bold', fontSize=9.5, alignment=1, textColor=colors.HexColor('#64748B'))),
                product_cell,
                price_cell,
                barcode_cell,
                test_cell
            ])

        table = Table(table_data, colWidths=col_widths, repeatRows=1)
        
        t_style = [
            ('BACKGROUND', (0,0), (-1,0), colors.HexColor('#F1F5F9')),
            ('GRID', (0,0), (-1,-1), 0.5, colors.HexColor('#CBD5E1')),
            ('VALIGN', (0,0), (-1,-1), 'MIDDLE'),
            ('PADDING', (0,0), (-1,-1), 4),
            ('TOPPADDING', (0,1), (-1,-1), 4),
            ('BOTTOMPADDING', (0,1), (-1,-1), 4),
        ]

        # Alternating background colors
        for r_idx in range(1, len(table_data)):
            bg = colors.HexColor('#FFFFFF') if r_idx % 2 != 0 else colors.HexColor('#F8FAFC')
            t_style.append(('BACKGROUND', (0, r_idx), (-1, r_idx), bg))

        table.setStyle(TableStyle(t_style))
        story.append(table)

        if page_idx == 0:
            story.append(PageBreak())
        else:
            story.append(Spacer(1, 10))
            # Instructions box
            note_data = [[
                Paragraph(
                    "<b>Testing Instructions:</b><br/>"
                    "1. <b>Bulk Upload:</b> In the app, go to <b>Product Management &rarr; More Options (&vellip;) &rarr; Import from CSV</b> and select <code>products_inventory.csv</code>.<br/>"
                    "2. <b>Barcode Scanning:</b> Open the Scan tab in StorePulse and point your camera directly at the barcode images on this sheet (either on-screen or printed).<br/>"
                    "3. <b>Cart Verification:</b> Check off the boxes above once the item name, price, and barcode match in your live cart.",
                    ParagraphStyle('Inst', fontName='Helvetica', fontSize=8, leading=11, textColor=colors.HexColor('#334155'))
                )
            ]]
            note_table = Table(note_data, colWidths=[523])
            note_table.setStyle(TableStyle([
                ('BACKGROUND', (0,0), (-1,-1), colors.HexColor('#F0FDF4')),
                ('BOX', (0,0), (-1,-1), 1, colors.HexColor('#86EFAC')),
                ('PADDING', (0,0), (-1,-1), 6),
            ]))
            story.append(note_table)

    doc.build(story)
    
    # Also copy to artifacts dir
    import shutil
    shutil.copy(pdf_path, os.path.join(ARTIFACT_DIR, "barcodes_price_list.pdf"))
    
    print("  [OK] PDF generated successfully.")
    return pdf_path

if __name__ == "__main__":
    imgs = generate_barcode_images()
    csv_f = generate_csv()
    xlsx_f = generate_excel()
    pdf_f = generate_pdf(imgs)
    print("\nAll deliverables generated successfully!")
    print(f"1. Excel: {xlsx_f}")
    print(f"2. CSV: {csv_f}")
    print(f"3. PDF: {pdf_f}")
    print(f"4. Barcode images: {BARCODE_IMG_DIR} ({len(imgs)} PNGs)")
