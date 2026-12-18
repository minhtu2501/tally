/// Companies on HNX and UPCoM, the Vietnamese exchanges that Yahoo Finance does not cover. A ticker on
/// this list is asked for at VNDirect.
///
/// The list was made by hand on 2026-12-18, and the app never downloads it:
/// https://api-finfo.vndirect.com.vn/v4/stocks?q=floor:HNX,UPCOM~type:STOCK,IFC~status:listed&size=3000
/// It has 299 symbols on HNX and 806 on UPCoM. Names are `companyNameEng`, or `companyName` without one.
/// A company that moves to HOSE keeps working, because VNDirect covers HOSE too.
enum VietnameseListings {
    static func company(_ symbol: String) -> String? { companies[symbol] }

    /// Listed symbols that are also in the S&P 500. Typed without a market, they mean the US company.
    /// FOX is in the index too but left out: Tally's users know FPT Telecom better than Fox Corporation.
    ///
    /// Compared by hand on 2026-12-18 with the 2026-12-07 revision of
    /// https://github.com/datasets/s-and-p-500-companies
    static let alsoInSP500 = Set("""
        AIG AME AMP APP BAX CAT CLX CMI CMS CNC DLR DOC DRI DVN EME GLW GPC
        HLT MAS MCO MPC MTB NUE PCG PEG RCL SJM STT TFC TRV UPS VMC VST VTR
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static let companies: [String: String] = Dictionary(uniqueKeysWithValues: (hnx + "\n" + upcom).split(separator: "\n").map { line in
        let parts = line.split(separator: " ", maxSplits: 1)
        return (String(parts[0]), String(parts[1]))
    })

    static let hnx = """
        ADC Art Design and Communication Joint Stock Company
        ALT Alta Company
        AMC Asia Mineral Joint Stock Company
        AME Alphanam E&C JSC
        AMV American Vietnamese Biotech Incorporation
        API Asia - Pacific Investment JSC
        APS Asia - Pacific Securities Joint Stock Company
        ARM General Aviation Import – Export JSC
        ATS ATS Investment Group Joint Stock Company
        BAB Bac A Commercial Joint Stock Bank
        BAX Thong Nhat Joint Stock Company
        BBS Vicem Packaging But Son Joint Stock Company
        BCC BimSon Cement JSC
        BCF Bich Chi Food Company
        BED Danang Books and School Equipment JSC
        BKC Bac Kan Mineral Joint Stock Corporation
        BNA Bao Ngoc Investment Production Corporation
        BPC Vicem Packaging Bim Son Joint Stock Company
        BTS Vicem But Son Cement Joint Stock Company
        BTW Ben Thanh Water Supply Joint Stock Company
        BVS Bao Viet Securities Joint Stock Company
        BXH Haiphong Packing VICEM Joint Stock Company
        C69 1369 CONSTRUCTION JOINT STOCK COMPANY
        CAG An Giang Port Joint-Stock Company
        CAN Halong Canned Food Joint Stock Corporation
        CAP Yen Bai Joint Stock Forest Agricultural Products and Foodstuff Company
        CAR Tri Viet Education Group Joint Stock Company
        CCR Cam Ranh Port JSC
        CDN Danang Port Joint Stock Company
        CEO C.E.O Group Joint Stock Company
        CET HTC HOLDING JOINT STOCK COMPANY
        CIA Cam Ranh International Airport Services JSC
        CJC Central Area Electrical Mechanical JSC
        CKV COKYVINA JSC
        CLH La Hien Cement Joint Stock Company
        CLM Vinacomin - Coal Import Export Joint Stock Company
        CMC CMC Investment JSC
        CMS CMH Vietnam Group JSC
        CPC Can Tho Pesticides Joint Stock Company
        CSC COTANA Group Joint Stock Company
        CST CAO SON COAL JOINT STOCK COMPANY
        CTB Hai Duong Pump Manufacturing JSC
        CTP CTP Group Corporation
        CTT Vinacomin - Machinery Joint Stock Company
        CX8 CONSTREXIM No. 8 Investment and Construction JSC
        D11 Real Estate 11 JSC
        DAD Da Nang Education Development and Investment JSC
        DAE Educational Book JSC In Da Nang City
        DC2 Development Investment Construction Number 2 JSC
        DHP Hai Phong Electrical Mechanical JSC
        DHT HaTay Pharmaceutical JSC
        DIH Development Investment Construction Hoi An JSC
        DL1 ALPHA SEVEN GROUP JOINT STOCK COMPANY
        DNC Hai Phong Electricity Water Machine Assembly Joint Stock Company
        DNP DNP Holding JSC
        DP3 Central Pharmaceutical Joint Stock Company No3
        DS3 DS3 Joint Stock Company
        DST Sao Thang Long Investment Joint Stock Company
        DTD Thanh Dat Investment Development JSC
        DTG TIPHARCO Pharmaceutical Joint Stock Company
        DTK Vinacomin - Power Holding Corporation
        DVM Vietnam Medicinal Materials Joint Stock Company
        DXP Doan Xa Port JSC
        EBS Educational Book JSC in Hanoi City
        ECI Education Cartography and Illustration JSC
        EID Hanoi Education Development and Investment JSC
        EVS Everest Securities Joint Stock Company
        FID Vietnam Enterprise Investment and Development JSC
        GDW Gia Dinh Water Supply Joint Stock Company
        GIC VSC GREEN LOGISTICS JOINT STOCK COMPANY
        GKM GKM Holdings Joint Stock Company
        GLT Global Electrical Technology Corp.
        GMA G-AUTOMOBILE ., JSC
        GMX My Xuan Brick Tile Pottery and Construction
        HAD Hanoi – Hai Duong Beer JSC
        HAT Hanoi Beer Trading JSC
        HBS Hoa Binh Securities JSC
        HCC Hoa Cam Concrete JSC
        HCT Hai Phong Cement Transport and Trading JSC
        HDA DONG A Paint JSC
        HEV Higher Educational and Vocational Book JSC
        HGM Ha Giang Mineral and Mechanics JSC
        HHC Haiha Confectionery JSC
        HJS Nam Mu Hydropower JSC
        HKT QP Holdings Joint Stock Company
        HLC Vinacomin - HaLam Coal JSC
        HLD HUDLAND Real Estate Investment and Development Joint Stock Company
        HMH HAI MINH Corporation
        HMR Hoang Mai Stone Joint Stock Company
        HOM VICEM Hoang Mai Cement JSC
        HTC HocMon Trade JSC
        HUT Tasco JSC
        HVT Viet Tri Chemicals JSC
        ICG Song Hong construction Joint Stock Company (INCOMEX)
        IDC IDICO Corporation - JSC
        IDJ IDJ VIETNAM INVESTMENT JOINT STOCK COMPANY
        IDV Vinh Phuc Infrastructure Development Joint Stock Company
        INC IDICO Investment Consultancy JSC
        INN Agriculture Printing and Packaging JSC
        IPA I.P.A Investment Group JSC
        ITQ Thien Quang Group JSC
        IVS Guotai Haitong Securities (Vietnam) Corp. – Ho Chi Minh Branch
        KDM GCL Group Joint Stock Company
        KHS Kien Hung Joint Stock Company
        KKC Thanh Thai Group Joint Stock Company
        KMT Central Vietnam Metal Corporation
        KSD DNA Investment Joint Stock Company
        KSF Sunshine Group JSC
        KST KASATI JSC
        KSV Vinacomin - Minerals Holding Corporation
        KTS Kon Tum Sugar JSC
        L14 Licogi 14 JSC
        L18 Investment and Construction JSC No.18
        L40 40 Investment And Construction Joint Stock Company
        LAS Lam Thao Fertilizers & Chemicals Joint Stock Company
        LBE LVA Trading and Services JSC
        LCD Erection Electromechanics Testing JSC
        LDP Lam Dong Pharmaceutical JSC
        LHC Lam Dong investment hydraulic construction JSC
        LIG Licogi 13 Joint Stock Company
        MAC Macstar Group Corporation
        MAS Danang Airports Services Joint-Stock Company
        MBG MBG Group Joint Stock Company
        MBS MB Securities Joint Stock Company
        MCC High - Grade Brick - Tile Corporation
        MCF Mechannics Construction and Foodstuff JSC
        MCO BDC Vietnam Investment and Construction JSC
        MDC Vinacomin - Mong Duong Coal JSC
        MED MEDIPLANTEX NATIONAL PHARMACEUTICAL JOINT STOCK COMPANY
        MEL Me Lin Steel Joint Stock Company
        MIC Quang Nam Mineral Industry Corporation
        MKV Cai Lay Veterinary Pharmaceutical JSC
        MST MST Investment Joint Stock Company
        MVB Vinacomin - VietBac Mining Industry Holding Corporation
        NAG Nagakawa Group JSC
        NAP Nghetinh Port Joint Stock Company
        NBC Vinacomin - Nui Beo Coal JSC
        NBP Ninhbinh Thermal Power JSC
        NBW Nha Be Water Supply Joint Stock Company
        NDN Danang Housing Investment Development Joint Stock Company
        NDX Danang Housing Development joint stock company
        NET Net Detergent JSC
        NFC Ninh Binh Phosphate Fertilizer Joint Stock Company
        NHC Nhi Hiep Brick-Tile Co-Operation
        NRC National Realty Corporation Joint Stock Company
        NSH Song Hong Aluminum Shalumi Group Joint Stock Company
        NST Ngan Son JSC
        NTH Nuoc trong Hydro-Power Joint Stock Company
        NTP Tien Phong Plastic JSC
        NVB National Citizen Commercial Joint Stock Bank
        OCH One Capital Joint Stock Company
        ONE One Communication Technology Corporation
        PBP PETROVIETNAM PACKAGING JOINT STOCK COMPANY
        PCE Central PetroVietnam Fertilizer and Chemicals Joint stock company
        PCH Picomat Holding Joint Stock Company
        PCT Global Pacific Shipping JSC
        PDB DIN capital investment group joint stock company
        PEN Petrolimex Installation No.III Joint Stock Company
        PGN Plastic Additives Joint Stock Company
        PGS Southern gas trading joint stock company
        PGT PGT Holdings JSC
        PHN Ha Noi Battery Joint Stock Company
        PIA Petrolimex Information Technology and Telecommunication Joint Stock Company
        PIC PC3 Investment Joint Stock Company
        PJC Petrolimex Hanoi Transportation and Trading Joint Stock Company
        PLC Petrolimex Petrochemical Corporation -JSC
        PMB North Petro Vietnam Fertilizer & Chemicals Joint Stock Company
        PMC Pharmedic Pharmaceutical Medicinal JSC
        PMP DAM PHU MY PACKAGING JOINT STOCK COMPANY
        PMS Petroleum Mechanical Stock Company
        POT Post and Telecommunication Equipment JSC
        PPE PP Enterprise Investment Consultancy Joint Stock Company
        PPP Phong Phu Pharmaceutical JSC
        PPS PetroVietnam Power Services JSC
        PPT PETRO TIMES JOINT STOCK COMPANY
        PPY PetroVietnam Oil Phu Yen Joint Stock Company
        PRC Portserco JSC
        PRE PVI Reinsurance Joint-stock Corporation
        PSC Petrolimex Saigon Transportation and Service Joint Stock Company
        PSD Petroleum General Distribution Services Joint Stock Company
        PSE South-East PetroVietnam Fertilizer and Chemicals Joint Stock Company
        PSI Petrovietnam Securities Incorporated
        PSW South – West PetroVietnam Fertilizer and Chemicals Joint Stock Company
        PTD Phuc Thinh Design Construction Trading Corporation
        PTI Post & Telecommunication Joint Stock Insurance Corporation
        PTS Hai Phong Petrolimex Transportation and Services Joint Stock Company
        PTX Petrolimex Nghe Tinh Transportation and Service Joint Stock Company
        PV2 GENEA CAPITAL JOINT STOCK COMPANY
        PVB PetroVietnam Coating Joint Stock Company
        PVC Petrovietnam Chemical and Services Corporation
        PVG Petrovietnam LPG Joint Stock Company
        PVI PVI Holdings
        PVS Petro Vietnam Technical Services Corporation
        QHD Viet - Duc Welding Electrode Joint Stock Company
        QST Quang Ninh Book And Educational Equipment Joint Stock Company
        QTC Quang Nam Transportation Construction JSC
        RCL Cho Lon Real Estate JSC
        S55 Song Da 5.05 JSC
        S99 SCI Joint Stock Company
        SAF Safoco Foodstuff Joint Stock Company
        SCG SCG Construction Group Joint Stock Company
        SCI SCI E&C Joint stock company
        SD5 Song Da No. 5 JSC
        SD9 Song Da No 9 JSC
        SDC Song Da Consulting JSC
        SDG Can Tho Sadico Joint Stock Corporation
        SDN DongNai Paint Corporation
        SDU Song Da Urban Investment Constr. and Dev. Joint Stock Company
        SEB Mien Trung Power Investment and Development JSC
        SED Phuong Nam Education Investment and Development JSC
        SFN Saigon Fishing Net Joint Stock Company
        SGC Sa Giang Import Export Corporation
        SGD Educational Book JSC in Ho Chi Minh City
        SGH Saigon Hotel Corporation
        SHE Son Ha Development Of Renewable Energy Joint Stock Company
        SHN Hanoi Investment General Corporation
        SHS Saigon - Hanoi Securities JSC
        SJ1 Hung Hau Agricultural Corporation
        SJE Song Da No. 11 JSC
        SLS Son La Sugar Joint Stock Company
        SMN South Books & Educationnal Equipment JSC
        SMT Sametel Corporation
        SPC Saigon Plant Protection Joint Stock Company
        SRA SARA Vietnam Joint Stock Company
        SSM Steel Structure Manufacture JSC
        STC Book and Educational Equipment JSC in Ho Chi Minh city
        STP Song Da Industry Trade joint stock company
        SVN Vexilla Viet Nam Group Joint Stock Company
        SZB Sonadezi Long Binh Shareholding Company
        TA9 Thanh An 96 Installation and Construction Joint Stock Company
        TD6 Deo Nao-Coc Sau-TKV coal joint stock company
        TDT TDT Investment and Development Joint Stock Company
        TET Pristie Real Estate Joint Stock Company
        TFC Trang Corporation Joint Stock Company
        THB Ha Noi - Thanh Hoa Beer JSC
        THD THAIHOLDINGS JOINT STOCK COMPANY
        THS Song Da - Thanh Hoa Joint Stock Company
        THT Vinacomin - Ha Tu Coal JSC
        TIG Thang Long Investment Group Joint Stock Company
        TJC Transportation and Trading Services Joint Stock Company
        TKU Tung Kuang Industrial JSC
        TMB Vinacomin – Northern Coal Trading Joint Stock Company
        TMC Thu Duc Trading and Import - Export Joint Stock Company
        TMX Vicem Cement Trading JSC
        TNG TNG Investment and Trading JSC
        TOT TRANSIMEX LOGISTICS CORPORATION
        TPP Tan Phu Viet Nam JSC
        TSB Tiasang Battery Joint stock company
        TTC Thanh Thanh Joint Stock Company
        TTH Tien Thanh Service and Trading Joint Stock Company
        TTL Thang Long Joint Stock Corporation
        TTT Tay Ninh Tourist - Trading Joint Stock Company
        TV3 Power Engineering Consulting Joint Stock Company 3
        TV4 Power Engineering Consulting JSC 4
        TVC T-Corp Asset Management Corporation Joint Stock Company
        TVD Vinacomin - Vang Danh Coal Joint Stock Company
        TXM Vicem Gypsum and Cement Joint Stock Company
        UNI Sao Mai Viet Investment and Development Joint Stock Company
        V12 Viet Nam Construction Joint Stock Company No 12
        V21 Vinaconex 21 JSC
        VBC Vinh Plastic and Bags JSC
        VC1 Construction JSC No 1
        VC2 VINA2 Investment and Construction Joint Stock Company
        VC3 NAM MEKONG GROUP JOINT STOCK COMPANY
        VC6 Visicons Construction and Investment Joint Stock Company
        VC7 BGI GROUP JOINT STOCK COMPANY
        VC9 No. 9 Construction Join Stock Company
        VCC Vinaconex 25 JSC
        VCM Vinaconex Trading and Manpower JSC
        VCS VICOSTONE Joint Stock Company
        VDL LamDong Foodstuffs Joint Stock Company
        VE1 VNECO 1 Electricity Construction JSC
        VE3 VNECO 3 Electricity Construction JSC
        VE4 VNECO4 Electricity Construction JSC
        VFS Viet First Securities Corporation
        VGP The Vegetexco Port JSC
        VGS Vietnam Germany Steel Pipe JSC
        VHE Vinaherbfoods Joint Stock Company
        VHL Viglacera Ha Long JSC
        VIF Viet Nam Forestry Corporation - Joint Stock company
        VIG Viet Nam Financial Investment Securities Corporation
        VIT Viglacera Tien Son JSC
        VLA Van Lang Technology Development and Investment JSC
        VMC Vimeco JSC
        VMS Vietnam Maritime Development JSC
        VNC Vinacontrol Group Corporation
        VNF Vinafreight Joint Stock Company
        VNR Vietnam National Reinsurance Corporation
        VNT The Van cargoes and Foreign trade logistics Joint Stock Company
        VSA Vietnam Ocean Shipping Agency Corporation
        VSM Central Container Joint stock company
        VTC VTC Telecommunications JSC
        VTH Viet Thai Electric Cable Corporation
        VTJ Vi Na Ta Ba Trading & Investment Joint-stock Company
        VTV VICEM Materials Transport Cement Joint Stock Company
        VTZ VIET THANH PLASTIC TRADING AND MANUFACTURING JOINT STOCK COMPANY
        WCS West Coach Station JSC
        WSS Wall Street Securities Joint Stock Company
        X20 X20 Joint Stock Company
        """

    static let upcom = """
        A32 32 Joint Stock Company
        AAH Hop Nhat Joint Stock Company
        AAS SmartInvest Securities Joint Stock Company
        AAV AAV Group Joint Stock Company
        ABB An Binh Commercial Joint Stock Bank
        ABC VMG Media Joint Stock Company
        ABI Agriculture Bank Insurance Joint - Stock Corporation (ABIC)
        ABW An Binh Securities Joint Stock Company
        ACE An Giang Centrifugal Concrete Joint Stock Company
        ACM A Cuong Mineral Group JSC
        ACS Architects & Construction Service Corporation
        ACV Airports Corporation of Vietnam - JSC
        AG1 28.1 Joint Stock Company
        AGF An Giang Fisheries Import & Export Joint Stock Company
        AGM An Giang Import Export Company
        AGP AGIMEXPHARM PHARMACEUTICAL JOINT STOCK COMPANY
        AGX Saigon Export Foodstuffs and Agricultural Products Joint Stock Company
        AIC Viet Nam National Aviation Insurance Corporation
        AIG AIG Asia Ingredients Corporation
        ALC Au Lac Corporation
        ALV ALVICO Construction Joint Stock Company
        AMP Armephaco Joint Stock Company
        AMS AMECC Mechanical Construction Joint Stock Company
        ANI ANI Joint Stock Company
        APC An Phu Irradiation Joint Stock Company
        APF Quang Ngai Agricultural Products and Foodstuff Joint Stock Company
        APL Vvmi-Mechanical And Pressure Equipment Joint Stock Company
        APP Additives and Petroleum Products JSC
        APT Saigon Aquatic Products Trading Joint Stock Company
        ART BOS Securities Joint Stock Company
        ATA Ntaco Corporation
        ATG ATG Planet Joint Stock Company
        AVC A Vuong Hydropower Joint Stock Company
        AVG EUROPE VIETNAM INTERNATIONAL FERTILIZER JOINT STOCK COMPANY
        BAL Beer - Alcohol - Beverage Packaging Joint Stock Company
        BBH Hoang Thach Bagging Joint Stock Company
        BBM Ha Noi - Nam Dinh Beer Joint Stock Company
        BBT Bong Bach Tuyet Joint Stock Company
        BCA B.C.H Joint Stock Company
        BCB 397 Joint Stock Company
        BCP ENLIE PHARMACEUTICAL JOINT STOCK COMPANY
        BCV Vimico - Bang Giang Travel And Trading Joint Stock Company
        BDG Protrade Garment Joint Stock Company
        BDT Dong Thap Building Materials & Construction Joint Stock Company
        BDW BINHDINH Water Supply and Sewerage Joint Stock Company
        BEL VIETTRONICS BIEN HOA JOINT STOCK COMPANY
        BGE BCG Energy Joint Stock Company
        BGW Bac Giang Clean Water Joint Stock Company
        BHA Bac Ha Hydropower JSC
        BHC Bien Hoa Concrete JSC
        BHG Bien Ho Tea Joint Stock Company
        BHH Ha Noi Hung Yen 89 Beer Joint Stock Company
        BHI Sai Gon - Ha Noi Insurance Corporation
        BHK Ha Noi Kim Bai Beer Joint Stock Company
        BHP Hanoi - Haiphong Beer Joint Stock Company
        BIG BIG Investment Group Joint Stock Company
        BIO Nha Trang Vaccines And Biological Products Joint Stock Company
        BLF Bac Lieu Fisheries Joint Stock Company
        BLI BAO LONG INSURANCE CORPORATION
        BLN Lien Ninh Transport and Service Joint Stock Company
        BLT Binh Dinh Food Joint stock company
        BMD Binh Thuan Environmental Urban Service Joint stock company
        BMF Dong Nai Building Material and Fuel Joint Stock Company
        BMG Binh Minh Garment Joint Stock Company
        BMK Black Cat Insulation Technical Joint Stock Company
        BMS Bao Minh Securities Company
        BMV Vinafood 1 Flour Joint Stock Company
        BNW Bac Ninh Clean Water Joint Stock Company
        BOT Thai Ha Bridge BOT Joint Stock Company
        BQB Hanoi - Quang Binh Beer Joint Stock Company
        BQP Binh Thuan High Quality Plastic Joint Stock Company
        BRR BaRia Rubber Joint Stock Company
        BRS Ba Ria Urban Service Joint Stock Company
        BSA Buon Don Hydropower Joint Stock Company
        BSD Sai Gon - Dong Xuan Beer Alcohol Joint Stock Company
        BSG Saigon Passenger Transport Joint Stock Company
        BSH Sai Gon - Ha Noi Beer Corporation
        BSL Saigon - Songlam Beer Joint Stock Company
        BSP Sai Gon - Phu Tho beer JSC
        BSQ Sai gon - Quang ngai Beer Joint Stock Company
        BT1 Central Plant Protection Joint Stock Company No.1
        BT6 Beton 6 Corporation
        BTB Ha Noi - Thai Binh Beer Joint Stock Company
        BTD Thuduc Centrifugal Concrete Joint Stock Company
        BTG Tien Giang Packaging Joint Stock Company
        BTH Ha Noi Transformer Manufacturing and Electric Material JSC
        BTN Binh Dinh Bitco Investment Joint Stock Company
        BTU Bentre urban project joint stock company
        BTV Ben Thanh Tourist Service Corporation
        BVG Bac Viet Group Joint Stock Company
        BVL BV Land Joint Stock Company
        BVN VietNam Cotton Joint Stock Company
        BWA Bao Loc Supply Sewerage and Construction Joint Stock Company
        BWS Ba Ria - Vung Tau Water Supply Joint Stock Company
        C22 22 Joint Stock Company
        C4G CIENCO4 Group Joint Stock Company
        C92 Construction and Investment JSC No. 492
        CAD CADOVIMEX Seafood Import-Export and Processing JSC
        CAT SEAPRIMEXCO-VIETNAM
        CBI Cao Bang Cast Iron & Steel JSC
        CBS Cao Bang Sugar JSC
        CC1 Construction Corporation No.1 Joint Stock Company
        CCA Can Tho Import Export Seafood Joint Stock Company
        CCM Can Tho Mineral and Cement JSC
        CCP Hai Phong Cua Cam Port Joint Stock Company
        CCS Brilliant Chip Joint Stock Company
        CCT Can Tho Port Joint Stock Company
        CCV VCC Engineering Consultants Joint Stock Company
        CDG Cau Duong Joint Stock Company
        CDO Consultancy Design And Urban Development Joint Stock Company
        CDP Codupha Central Pharmaceutical Joint Stock Company
        CDR Dong Nai Rubber Construction Joint Stock Company
        CEN CENCON Viet Nam Joint Stock Company
        CFM CFM Private Equity Joint Stock Company
        CFV Thang Loi Coffee Joint Stock Company
        CGV Vinaceglass Joint Stock Company
        CH5 Ha Noi Construction Joint Stock Company No5
        CHC Cam Ha Joint Stock Company
        CHS Ho Chi Minh City Public Lighting Joint Stock Company
        CI5 No.5 Construction Investment JSC
        CID Construction and Infrastructure Development JSC
        CIP Construction and Industrial Production Joint Stock Company
        CK8 120 Mechanical Joint Stock Company
        CKA An Giang Mechanical Joint Stock Company
        CKD Dong Anh Mechanical JSC
        CLI CNCTech Group Joint Stock Company
        CLX Cho Lon Investment and Import Export Corporation
        CMD Construction Material & Interior Decoration Joint Stock Company
        CMF Cholimex Food Joint Stock Company
        CMI CMISTONE Viet Nam JSC
        CMK Vinacomin - MaoKhe Mechanical Joint Stock Company
        CMM Camimex Joint Stock Company
        CMN Colusa - Miliket Foodstuff Joint Stock Company
        CMP Chan May Port Joint Stock Company
        CMT Information And Networking Technology Joint Stock Company
        CMW Ca Mau Water Supply Joint Stock Company
        CNA Nghe An Tea Corporation Joint Stock Company
        CNC Traphaco High Tech JSC.
        CNN Consult. and Insp. Joint Stock Company of Constr. Tech. and Equip.
        CNT CNT Group Corporation
        CPA Phuoc An Coffee Joint Stock Company
        CPH Hai Phong Funeral Services Joint Stock Company
        CPI Cai Lan Port Investment Joint Stock Company
        CQN Quang Ninh Port Joint Stock Company
        CQT VVMI Quan Trieu Cement Joint Stock Company
        CSI Kirin Securities Joint Stock Company
        CT3 Project 3 Construction And Investment Joint Stock Company
        CT6 Construction JSC No. 6
        CTW Can Tho Water Supply - Sewerage Joint Stock Company
        CTX Vietnam Investment Construction and Trading Joint Stock Corporation
        CVN Viet Nam joint stock company
        DAC 382 Dong Anh Joint Stock Company
        DAS Da Nang Petroleum Machinery - Technology Joint Stock Company
        DBM DakLak Pharmaceutical Medical Equipment JSC
        DC1 Development Investment Construction Number 1 Joint Stock Company
        DCDS Dragon Capital Vietfund Management Joint stock company
        DCF Design and Construction Join Stock Company No.1
        DCG DAP CAU GARMENT CORPORATION JOINT STOCK COMPANY
        DCH Ha Noi cadastral survey Joint stock Company
        DCR Cosevco Ceramic Tiles Joint Stock Company
        DCS Dai Chau Group Joint Stock Company
        DCT Dong Nai Roof Sheet & Construction Joint Stock Company
        DCV Dragon Capital Vietfund Management Joint stock company
        DDB Dong Duong Construction And Trading Joint Stock Company
        DDG Indochine Import Export Investment Industrial Joint Stock Company
        DDH HAI PHONG WATERWAY TRAFFIC ASSURANCE JOINT STOCK COMPANY
        DDM Dong Do Marine Joint Stock Company
        DDN Da Nang Pharmaceutical Medical Equipment JSC
        DDV DAP-VINACHEM Joint Stock Company
        DFC Dong Anh C&F Joint Stock Company
        DFF Dua Fat Group Joint Stock Company
        DGT Dona Transportation Construction JSC
        DHB Ha Bac Nitrogenous Fertilizer & Chemicals Joint Stock Company
        DHD Hai Duong Pharmaceutical Medical Materials Joint Stock Company
        DHN Ha Noi Pharma Joint Stock Company
        DIC DIC Investment and Trading Joint Stock Company
        DID DIC Dong Tien JSC
        DKC Lang Son Market Joint Stock Company
        DKG DLH Industrial Lime Joint Stock Company
        DLD Dak lak Tourist Joint Stock Company
        DLR Da Lat Real Estate JSC
        DLT Vinacomin - Tourism & Trading Joint Stock Company
        DM7 Det May 7 Joint Stock Company
        DMN DOMENAL Joint Stock Company
        DNA An Giang Power and Water Supply Joint Stock Company
        DND Dong Nai Material & Building Investment Joint Stock Company
        DNE Da Nang Urban Environment Joint Stock Company
        DNH Da Nhim - Ham Thuan - Da Mi Hydro Power Joint Stock Company
        DNL Da Nang Port Logistics Joint Stock Company
        DNM DANAMECO Medical Joint Stock Corporation
        DNN Da Nang Water Supply Joint Stock Company
        DNT Dong Nai Tourist Joint Stock Company
        DNW DONG NAI WATER JOINT STOCK COMPANY
        DOC Dong Nai Joint Stock Company Of Agricultural Material
        DOP Dong Thap Petroleum Transportations Joint Stock Company
        DP1 Central Pharmaceutical CPC1.JSC
        DP2 Central Pharmaceutical Joint stock company No2
        DPC DaNang Plastic Joint Stock Company
        DPH Hai Phong Pharmaceutical Joint Stock Company
        DPP Dong Nai Pharmaceutical Joint Stock Company
        DRG DakLak Rubber Joint Stock Company
        DRI Dak Lak Rubber Investment Joint Stock Company
        DSD DHC SUOI DOI CORPORATION
        DSG Dap Cau Sheet Glass Joint Stock Company
        DSP Phu Tho Tourist Service JSC
        DTC Viglacera Dong Trieu JSC
        DTH Thanh Hoa Pharmaceutical Medical Material Joint Stock Company
        DTI Duc Trung Investment Joint Stock Company
        DTP Ha Noi CPC1 Pharmaceutical Joint Stock Company
        DTR Dong Tay Land Corporation
        DUS Dalat Urban Service Joint Stock Company
        DVC Hai Phong Port Trading and Services Joint Stock Company
        DVG Dai Viet Group DVG Joint Stock Company
        DVN Viet Nam Pharmaceutical Corporation - Joint Stock Company
        DVW Dong Nai Water Supply Construction and Services Joint - Stock Company
        DWC DAKLAK WATER SUPPLY JOINT STOCK COMPANY
        DWS Dong Thap Water Supply & Urban Environment Joint Stock Company
        DXL Lang Son Tourism And Import – Export Joint Stock Company
        E12 Vneco12 Electricity Construction Joint Stock Company
        E29 29 INVESTMENT CONSTRUCTION AND ENGINEERING JOINT STOCK COMPANY
        EFI Education Financial Investment Joint Stock Company
        EGL Công ty cổ phần Môi trường đô thị Gia Lâm
        EIC EVN International Joint Stock Company
        EIN Electricity Investment- Service-Trade Joint Stock Company
        EME Electro Mechanical Corporation
        EMG Electrical Mechanical Equipment And Spare Parts Joint Stock Company
        EMS VNPost Express Joint Stock Company
        F88 F88 investment joint stock
        FBC Pho Yen Mechanical Joint Stock Company
        FCC Foodstuff Combina Torial Joint Stock Company
        FCS Ho Chi Minh City Food Joint Stock Company
        FGL Gia Lai Coffee Joint Stock Company
        FHN Hanoi Food Import - Export Joint Stock Company
        FHS Ho Chi Minh City Book Distribution Corporation
        FIC Fico Corporation - JSC
        FOC FPT ONLINE JOINT STOCK COMPANY
        FOX FPT Telecom Joint Stock Company
        FRC Forest Products Export Joint-Stock Company of Quang Nam
        FRM Saigon Forestry Import - Export Joint Stock Company
        FSO Viet Nam Fishery Mechanical Shipbuilding Joint Stock Company
        FT1 Machinery Spare Parts No1 Joint Stock Company
        FTI Friendship Trading - Industrial Joint Stock Company
        FTM Duc Quan Investment and Development Joint Stock Company
        G20 Vinh Phuc Textile Investment Joint Stock Company
        G36 36 Corporation
        GCB Petec Binh Dinh Joint Stock Company
        GCF G.C Food Joint Stock Company
        GDH GDC group joint stock company
        GER Geru Star Sport Joint Stock Company
        GGG GiaiPhong Motor JSC
        GH3 Hanoi Transport Project Joint Stock Company
        GLC Lao Cai Gold Joint Stock Company
        GLW Gia Lai Water Supply Sewerage Joint Stock Company
        GMC Garmex Saigon Corporation
        GND Dong Nai Brick And Tile Corporation
        GPC Green Plus Joint Stock Corporation
        GSM Huong Son Hydro Power Joint Stocks Company
        GTD Thuongdinh Footwear Joint Stock Company
        GTS Saigon Traffic Construction Joint Stock Company
        GTT Thuan Thao Corporation
        GTX Global tanker joint stock company
        GVT VietTri Paper Joint Stock Company
        H11 HUD101 Construction Joint Stock Company
        HAC Hai Phong Securities Joint Stock Company
        HAF Hanoi Foodstuff Joint Stock Company
        HAM Hau Giang Materials Joint Stock Company
        HAN Hanoi Construction Corporation - JSC
        HAV Hapro Vodka Joint Stock Company
        HBC Hoa Binh Construction Group Joint Stock Company
        HBD Binh Duong PP Pack Making Joint Stock Company
        HBH Habeco - Hai Phong Joint Stock Company
        HC1 Hanoi Construction Joint Stock Company No.1
        HC3 HaiPhong Construction Joint Stock Corporation No3
        HCI Hanoi Construction Investment Joint stock Company
        HD2 Housing Development Investment Joint Stock Company HUD2
        HD6 Hanoi Housing Development and Investment Joint Stock Company No 6
        HD8 Housing and Urban Development Investment Joint Stock Company HUD8
        HDM Hue Textile Garment Joint Stock Company
        HDP HaTinh Pharmaceutical Joint Stock Company
        HDW Hai Duong Water Joint Stock Company
        HEC Hydraulic Engineering Consultant Corporation II
        HEJ Vietnam Hydraulic Engineering Consultants Corporation - JSC
        HEP Hue Urban Environment and Public Works Joint Stock Company
        HES Hanoi Entertainment Services Corporation
        HFB Ho Chi Minh City Ferry Bridge Construction Joint Stock Company
        HFC HFC Petrol Joint Stock Company
        HFX Thanh Ha Production Export - Import Joint Stock Company
        HGI Hoang Anh Gia Lai International Investment
        HGT Huong Giang Tourist Joint Stock Company
        HHB Công ty Cổ phần Bia Hà Nội - Hồng Hà
        HHG Hoang Ha JSC
        HHN Ha Noi Goods services and transport Joint Stock Company
        HJC Hoaviet Joint Stock Company
        HKB Ha Noi - Kinh Bac Agriculture and Food JSC
        HLA Huu Lien Asia Corporation
        HLB Halong Beer And Beverage Joint Stock Company
        HLO Ha Lo Technologies Joint Stock Company
        HLS Hoang Lien Son Technical Ceramics Joint Stock Company
        HLT Hoang Thi Loan Textile & Garment Joint Stock Company
        HLY Yen Hung construction ceramic joint stock company
        HMD Minh Duc Chemical Stockshare Company
        HMG Vnsteel - Hanoi Steel Corporation
        HMS Hochiminh Museum Construction Joint Stock Company
        HNB Hanoi Transport Station JSC
        HND Hai Phong Thermal Power Joint Stock Company
        HNF HuuNghi Food Joint Stock Company
        HNG Hoang Anh Gia Lai Agricultural Joint Stock Company
        HNI Huu Nghi Garment Joint Stock Company
        HNM Hanoimilk JSC
        HNP Hanel Plastics Joint Stock Company
        HNR Hanoi Liquor and Beverage Joint Stock Company
        HOT Hoi An Tourist Service Joint Stock Company
        HPB PP Pack Marking JSC
        HPD Dak Doa Hydropower Joint Stock Company
        HPH Hung Phat Ha Bac Chemical Joint Stock Company
        HPI Hiep Phuoc Industrial Park Joint Stock Company
        HPO Hapulico Industry Joint Stock Company
        HPP Haiphong Paint Joint Stock Company
        HPT HPT Vietnam Corporation
        HPW Hai Phong water Joint stock company
        HRB Harec Investment and Trade Joint Stock Company
        HSA Hestia Joint Stock Company
        HSM HaNoi Textile And Garment Joint Stock Corporation
        HSP Hanoi Synthetic Paint Joint Stock Company
        HSV HSV Viet Nam Group Joint Stock Company
        HTE Ho Chi Minh City Electric Power Trading Investment Corporation
        HTM Hanoi Trade Joint Stock Corporation
        HTT Ha Tay Trading Joint stock company
        HU3 HUD3 Investment and Construction JSC.
        HU4 HUD4 Investment and Construction Joint Stock Company
        HU6 HUD6 city and housing development investment joint stock company
        HUG Hung Yen Garment Corporation - Joint Stock Company
        HVA HVA Investment Joint Stock Company
        HVX Vicem Hai Van Cement Joint Stock Company
        HWS Thua Thien Hue Water Supply Joint Stock Company
        IBD Binh Duong General Printing Joint Stock Company
        ICC Industrial Construction Joint Stock Company
        ICF Investment Commerce Fisheries Corporation
        ICI Industrial Construction and Investment Joint stock company
        ICN IDICO Investment Construction Oil and Natural Gas JSC
        IDP LOF INTERNATIONAL DAIRY PRODUCTS JOINT STOCK COMPANY
        IFS Interfood Shareholding Company
        ILA ILA Joint Stock Company
        ILC International Labor and Services JSC
        ILS International Investment Trade and Service Joint Stock Company
        IME Mechanical and Industrial construction Joint Stock Company
        IN4 No.4 Printing Joint Stock Company
        IRC Industrial Rubber JSC
        ISG International Shipping and Labour Cooperation J.S.C
        ISH IDICO Srok Phu Mieng Hydropower Joint Stock Company
        IST Tan Cang Song Than ICD Joint Stock Company
        ITA TAN TAO INVESTMENT AND INDUSTRY CORPORATION
        ITS Vinacomin – Investment, Trading and Service Joint Stock Company
        JOS Minh Hai Export Frozen Seafood Processing Joint-Stock Company
        KAI KAFI Securities Corporation
        KCB Cao Bang Mineral and Metallurgical Joint Stock Company
        KGM Kien Giang Import and Export JSC
        KHD Hai Duong Mineral Eineal Processing Joint Stock Company
        KHW Khanh Hoa Water Supply And Sewerage Joint Stock Company
        KHX Khanh Hoa Distribution Joint stock company
        KIP Vietnam K.I.P Joint Stock Company
        KPF Koji asset invesment joint stock company
        KSQ CNC capltal Viet Nam jiont stock company
        KTC Kien Giang Trading Joint Stock Company
        KTL ThangLong Metal Wares Joint Stock Company
        KTT KTT Investment Group Joint Stock Company
        KVC Kim Vi Inox Import Export Production Joint Stock Company
        L12 Licogi 12 Joint Stock Company
        L35 LILAMA Erection Mechanical JSC
        L43 Lilama 45.3 Joint Stock Company
        L45 Lilama 45.1 Joint Stock Company
        L61 Lilama 69.1 Joint Stock Company
        L62 LILAMA 69 - 2 Joint Stock company
        L63 Lilama 69-3 Joint Stock Company
        LAI IDICO Long An Investment Construction JSC
        LAW LONG AN WATER SUPPLY SEWERAGE JOINT STOCK COMPANY
        LCM Lao Cai Mineral Exploitation & Processing Joint Stock Company
        LDW Lam Dong Water Supply And Sewerage Company Ltd.
        LEC Central Power Real Estate Joint Stock Company
        LG9 Mechanized Construction And Installation Joint Stock Company
        LIC LICOGI Corporation - JSC
        LKW Long Khanh Water Supply Joint Stock Company
        LLM Vietnam Machinery Installation Corporation - JSC
        LM3 Lilama 3 Joint Stock Company
        LM7 Lilama 7 JSC
        LMC LUMI Holdings Joint Stock Company
        LMH QUOC TE HOLDING JOINT STOCK COMPANY
        LMI IDICO Machinery Erection Construction Investment Joint Stock Company
        LNC LENINH JOINT STOCK COMPANY
        LO5 Lilama No.5 JSC
        LPT Lap Phuong Thanh Production and Trading Joint Stock Company
        LQN LICOGI QUANG NGAI JOINT STOCK COMPANY
        LSG Saigon Vi Na Real Estate Joint Stock Company
        LTC Low Current -Telecom Joint Stock Company
        LUT Luong Tai Construction JSC
        M10 Garment 10 Corporation - Joint Stock Company
        MA1 MACHINERY JOINT STOCK COMPANY
        MBN Bac Ninh Urban Environment And Public Works Joint Stock Company
        MBT Minh Bao Tin Real Estate Services Joint Stock Company
        MCG MCG Energy and Real Estate JSC
        MDA Dong Anh Urban Environment Joint Stock Company
        MDF MDF VRG Quang Tri Wood Joint Stock Company
        MEC Song Da Mechanical - Assembling Joint Stock Company
        MEF MEINFA Joint Stock Company
        MES Mechanical, Engineering Service Joint Stock Company
        MFS Mobifone Service JSC
        MGC Vinacomin - Mining Geology Joint Stock Company
        MGG Duc Giang Corporation
        MGR MGROUP GROUP CORPORATION
        MH3 Binh Long Rubber Industrial Park Corporation
        MIE Machines and Industrial Equipment Corporation
        MKP Mekophar Chemical Pharmaceutical Joint Stock Company
        MLC Lao Cai urban Environment Joint stock company
        MLS Mitraco Livestock Joint Stock Company
        MML Masan MeatLife Corporation
        MNB Nhabe Garment Corporation Joint Stock Company
        MND Nam Dinh Environment Joint Stock Company
        MPC Minh Phu Seafood Corp.
        MPT MPT Group Joint Stock Company
        MPY Phu Yen Town Environment Joint stock company
        MQB Quang Binh Environment and Urban Development Joint Stock Company
        MQN Quang Ngai Urban Environment Joint Stock Company
        MRF Merufa Joint Stock Company
        MSR MASAN HIGH-TECH MATERIALS CORPORATION
        MTA Ha Tinh Minerals and Trading Joint Stock Corporation
        MTB THAI BINH ENVIRONMENT AND URBAN PROJECTS JOINT STOCK COMPANY
        MTG MT GAS Joint Stock Company
        MTH Ha Dong Environment Public Service Joint Stock Company
        MTL Tu Liem Urban Environment Service Joint Stock Company
        MTP Medipharco Pharmaceutical Joint Stock Company
        MTS Vinacomin - Materials Trading Joint stock company
        MTV Vung Tau Environment Services and Urban Project Joint Stock Company
        MVC Binh Duong Building Materials & Construction Corporation
        MVN Vietnam Maritime Corp.
        NAC National of general construction consultants Joint Stock Company
        NAS Vietnam Airport Services Joint Stock Company
        NAU Nghe An Urban Works & Environment Joint Stock Company
        NAW Nghe An Water Supply Joint Stock Company
        NBE North Book and Educational equipment Joint Stock Company
        NBT Ben Tre water supply and sewerage joint stock company
        NCG Anova Agri Investment Joint Stock Company
        NCS Noibai Catering Services Joint Stock Company
        ND2 Northern Electricity Development and Investment Joint Stock Company No. 2
        NDC Nam Duoc Joint Stock Company
        NDP National Day Pharmaceutical Joint Stock Company
        NDT Nam Dinh Textile Garment Joint Stock Corporation
        NDW NAM DINH WATER SUPPLY JOINT STOCK COMPANY
        NED North - West Electric Investment and Development Joint Stock Company
        NHD Nam Ha Phamaceutical Joint stock Company
        NHV NHV Investment Joint Stock Company
        NJC Nam Dinh Garment Joint Stock Company
        NLS Lang Son Water Supply and Drainage Joint stock Company
        NNT Ninh Thuan Water Supply Joint Stock Company
        NOS Oriental Shipping and Trading Joint Stock Company
        NQB QUANG BINH WATER SUPPLY JOINT STOCK COMPANY
        NQN Quang Ninh Clean Water Joint Stock Company
        NSG Saigon Plastic Joint Stock Company
        NSL Son La Water Supply Joint Stock Company
        NSS Dong Nai Agricultural Livestock Product Joint Stock Company
        NTF Nghe An Pharmaceutical Medical Material and Equipment Joint Stock Company
        NTT Nha Trang Textile & Garment Joint Stock Company
        NTW Nhon Trach Water Supply Joint Stock Company
        NUE Nha Trang Urban Environmental Joint Stock Company
        NVP Vinh Phuc Water Supply Joint Stock Company
        NWT Newway Transport Joint Stock Company
        NXT Kon Tum Construction Materials Supply and Production Joint Stock Company
        ODE ODE Media And Entertainment Group Joint Stock Company
        OIL PETROVIETNAM OIL CORPORATION
        ONW ONW Group Joint Stock Company
        PAI Petroleum Information Technology Telecom and Automation Joint Stock Company
        PAP Petro Vietnam Phuoc An Port Investment & Operation Joint Stock Company
        PAS PHUONG ANH INTERNATIONAL JOINT STOCK COMPANY
        PAT Viet Nam Apatite - Phosphorus Joint Stock Company
        PBC Pharbaco Central Pharmaceutical Joint Stock Company No.1
        PBT Petro Vietnam Building and Commercial JSC
        PCB Vietnam Public Joint Stock Commercial Bank
        PCC Petrolimex Construction 1 Joint Stock Company Group
        PCF PETEC Coffee Joint Stock Company
        PCG PetroVietNam Gas City Investment And Development Joint Stock Company
        PCM Post and Telecommunication Construction Material Joint Stock Company
        PDC Phuong Dong Petroleum Tourism Joint Stock Company
        PEG PETEC Trading And Investment Corporation
        PEQ Petrolimex Equipment JSC
        PFL Petroleum Dong Do JSC
        PGB Petrolimex Group Commercial Joint Stock Bank
        PHH Hong Ha Viet Nam Joint Stock Company
        PHP Port of Hai Phong Joint Stock Company
        PHS Phu Hung Securities Corporation
        PIS Pisico Binh Dinh Corporation - Joint Stock Company
        PIV PIV Joint Stock Company
        PJS Phu Hoa Tan water supply joint stock company
        PLA Petroleum Logistic Service and Investment Joint Stock Company
        PLE Petrolimex Engineering Joint Stock Company
        PLO Petec Logistics Joint Stock Company
        PMJ P&T Material Supply Joint-Stock Company
        PMT Telvina VietNam Communication Joint Stock Company
        PMW Phu My Water Supply Joint Stock Company
        PND Petrovietnam Oil Nam Dinh Joint Stock Company
        PNG PHU NHUAN TRADING JOINT STOCK COMPANY
        PNP Phu Huu – Newport Corporation
        PNT Phu Nhuan Technical Construction Joint Stock Company
        POB Petrovietnam Oil Hung Yen Joint Stock Company
        POM Pomina Steel Corporation
        POS PTSC Offshore Services Joint Stock Company
        POV Vung Ang Petroleum Joint Stock Company
        PPH Phong Phu Corporation
        PPI Pacific Infrastructure Project Development & Investment Corporation
        PQN PTSC Quang Ngai Joint Stock Company
        PRO Procimex Viet Nam JSC
        PRT Binh Duong Producing and Trading Corporation
        PSB Sao Mai – Ben Dinh Petroleum Investment Joint Stock Company
        PSL Phu Son Livestock Joint Stock Company
        PSN PTSC Thanh Hoa Technical Services Company
        PSP Dinh Vu Petroleum Services Port Joint Stock Company
        PTE Phu Tho Cement JSC
        PTG Phan Thiet Garment Import - Export Joint Stock Company
        PTH Ha Tay Petrolimex Transportation and Service Joint Stock Company
        PTM PTM automobile service trading and manufacturing joint stock company
        PTO Post and Telecommunication Services Construction Work JSC
        PTP Post Printing and Telecommunication Services Joint Stock Company
        PTT Indochina Petroleum Transportation Joint Stock Company
        PTV Petroleum Trading Joint Stock Company
        PVE Petrovietnam Engineering Consultancy JSC
        PVH Thanh Hoa Petroleum Construction Joint Stock Company
        PVL Petroleum Real Estate Joint Stock Company
        PVM Petrovietnam Machinery - Technology Joint Stock Company
        PVO PV OIL LUBE JOINT STOCK COMPANY
        PVR Hanoi PVR Investment Joint Stock Company
        PVV Vinaconex 39 Joint Stock Company
        PVX Petro Vietnam Construction Joint Stock Corporation
        PVY PetrovietNam Marine Shipyard Joint Stock Company
        PWA PETROWACO PROPERTY JOINT STOCK COMPANY
        PWS Phu Yen Water Supply and Sewerage Joint Stock Company
        PXA Petrovietnam – Nghe An Investment & Trading Joint stock company
        PXI Petroleum Industrial And Civil Construction Joint Stock Company
        PXL Long Son Petroleum Industrial Zone Investment Joint Stock Company
        PXM Mien Trung Petroleum Construction JSC
        PXS Petroleum Equipment Assembly And Metal Structure Joint Stock Company
        PXT Petroleum Pipeline & Tank Construction Company
        QBS Quang Binh Import And Export Joint Stock Company
        QCC Constr. Invest. and Telecom. Infra. Development Joint Stock Company
        QHW Quang Ninh Mineral Water Corporation
        QNC Quang Ninh Construction and Cement JSC
        QNS Quang Ngai Sugar Joint Stock Company
        QNT QUANG NAM CONSULTING AND INVESTMENT DEVELOPMENT JOINT STOCK COMPANY
        QNU Quang Nam Urban Environment Joint Stock Company
        QNW Quang Ngai Water Supply Sewerage And Construction Joint Stock Company
        QPH Que Phong Hydro power Joint Stock Company
        QSP QUY NHON NEW PORT JOINT STOCK COMPANY
        QTP Quang Ninh Thermal Power Joint Stock Company
        RAT Railway transport and trade joint stock company
        RBC Rubber Industry & Import - Export Corporation
        RCC VIETNAM RAILWAY CONSTRUCTION CORPORATION JOINT STOCK COMPANY
        RGG Công ty cổ phần Regal Group
        RIC Royal International Corporation
        RTB TANBIEN RUBBER JOINT STOCK COMPANY
        S12 Song Da No 12 Joint Stock Company
        S72 Song Da 7.02 Hydroelectric Joint Stock Company
        S74 Song Da 7.04 JSC
        SAC Sai Gon Port Stevedoring and Service Joint Stock Company
        SAL Vietnam Salvage Joint Stock Company
        SAS Southern Airports Services Joint Stock Company
        SB1 SaiGon - NgheTinh Beer Joint Stock Company
        SBB Saigon Binh Tay Beer Group Joint Stock Company
        SBD Sao Bac Dau Technologies Corporation
        SBH Song Ba Ha Hydro Power Joint Stock Company
        SBL Saigon Baclieu Beer Joint Stock Company
        SBM Bac Minh Development Investment Joint Stock Company
        SBR Song Be Rubber Joint Stock Company
        SBS SBS Securities Joint Stock Company
        SCC SHB Trading Investment Joint Stock Company
        SCD Chuong Duong Beverages Joint Stock Company
        SCJ Sai Son Cement JSC
        SCL Song Da Cao Cuong JSC
        SCO Seaproducts Mechanical Shareholding Company
        SD2 Song Da 2 JSC
        SD3 Song Da 3 JSC
        SD4 Song Da 4 JSC
        SD6 Song Da 6 Joint Stock Company
        SD7 Songda 7 JSC
        SD8 Song Da 8 JSC
        SDA SIMCO Song Da Joint Stock Company
        SDD Song Da Investment and Construction Joint Stock Company
        SDK Mechanical Engineering & Metallurgy Joint Stock Company
        SDP SDP Joint Stock Company
        SDT Song Da No 10 JSC
        SDV Sonadezi Services Joint Stock Company
        SDY Song Da Yaly Cement JSC
        SEA Viet Nam Seaproducts Joint Stock Company
        SEP Quang Tri General Trading Joint Stock Company
        SGB SAI GON BANK FOR INDUSTRY AND TRADE
        SGI SGI Holdings Investment JSC
        SGP Saigon Port Joint Stock Company
        SGS Saigon Shipping Joint Stock Company
        SHC Sai Gon Maritime Joint Stock Co. Ltd
        SID Saigon Co.op Investment Development JSC
        SIG Songda Investment and Trading Joint Stock Company
        SII Saigon Water Infrastructure Corporation
        SIV SIVICO Joint stock company
        SJF Sunstar Investment Joint Stock Company
        SJG Song Da Corporation
        SJM Sunspace Holdings Joint Stock Company
        SKH Khanh Hoa Sanest Soft Drink Joint Stock Company
        SKN Sanna Khanh Hoa Beverage Joint Stock Company
        SKV Khanh Hoa Salanganes Nest Soft Drink JSC
        SNC Nam Can Seaproducts Import Export Joint Stock Company
        SNZ Sonadezi Corporation
        SP2 Su Pan 2 Hydropower Joint Stock Company
        SPB Phu Bai Spinning Joint Stock Company
        SPD Danang Seaproducts Import-Export Corporation
        SPH Hanoi Seaproducts Import Export Joint Stock Company
        SPI Spiral galaxy joint stock company
        SPV Special Aquatic Products Joint Stock Company
        SRB Sara group JSC
        SSG Seagull Shipping Company
        SSH Sunshine Homes Development Joint Stock Company
        STD Saigon - Tay Do beer - Beverage joint stock company
        STH STH Holdings Joint Stock Company
        STS Sai Gon Transport Agency Joint Stock Company
        STT Saigontourist Transport Coporation
        STW SOCTRANG WATER SUPPLY JOINT STOCK COMPANY
        SVG Industrial Gas and Welding Electrode JSC
        SVH Song Vang HydroPower Joint Stock Company
        SWC Southern Waterborne Transport Corporation
        SZE Sonadezi Environment Joint Stock Company
        SZG Sonadezi Giang Dien Joint Stock Company
        TA6 Thanh An 665 Construction, Installation and Investment JSC
        TAB Freco Viet Nam Corporation
        TAH Thuan An Paper Service Trading Joint Stock Company
        TAR Trung An Hi - Tech Farming Joint Stock Company
        TAW Trung An Water Supply Joint Stock Company
        TBD Dong Anh Electrical Equipment Corporation - Joint Stock Company
        TBR Tan Binh Real Estate Joint Stock Company
        TBW Thai Binh Clean Water Joint Stock Company
        TCD TRACODI CONSTRUCTION HOLDINGS JOINT STOCK COMPANY
        TCJ Tochau JSC
        TCK Construction Machinery Corporation - JSC
        TCW Tan Cang Warehousing Joint stock company
        TDB Dinh Binh Hydro Power Joint Stock Company
        TDF Trung Do Joint Stock Company
        TDS Thu Duc Steel JSC
        TED Transport Engineering Design Incorporated
        TGG The Golden Group Joint Stock Company
        TGP Truong Phu JSC
        TH1 The Vietnam National General Export - Import Joint Stock Company No.1
        THM Tu Hai Ha Nam Joint Stock Company
        THN Thanh Hoa Water Supply Joint Stock Company
        THP Thuan Phuoc Seafoods and Trading Corporation
        THU Thanh Hoa Urban Environment and Works Joint Stock Company
        THW Tan Hoa Water Supply Joint Stock Company
        TID Tin Nghia Corporation
        TIE Telecommunications Industry Electronics Joint Stock Company
        TIN VietCredit Finance Joint Stock Company
        TIS Thai Nguyen Iron and Steel Joint Stock Corporation
        TKA Tan Khanh An JSC.
        TL4 Hydraulics Construction Corporation No.4
        TLP Thanh Le General Import - Export Trading Corporation
        TMG Thai Nguyen Non Ferous Metals Joint Stock Company
        TNA Thien Nam Trading Import Export JSC
        TNB Nha Be Steel JSC
        TNP Thi Nai Port Joint Stock Company
        TNS Thong Nhat Flat Steel Joint Stock Company
        TNW Thai Nguyen Water Joint stock company
        TOP Top One JSC
        TOS Tan Cang Offshore Services Joint Stock Company
        TOW Tra Noc - O Mon Water Supply Joint Stock company
        TPS Sai Gon Transportation Packing Joint Stock Company
        TQW Tuyen Quang Water Supply And Sewerage Joint Stock Company
        TR1 Traco Transport Joint Stock Corporation No.1
        TRS Tracimexco - Supply Chains and Agency Services JSC
        TRT RedstarCera JSC
        TRV Railway transport joint stock company
        TS3 One Member Limited Liability Company No 532
        TSD TruongSon Tourism Joint Stock Company Coecco
        TSG Sai Gon Railway of Telecommunication- Signalization Joint Stock Company
        TSJ Ha Noi Tourist Service Joint Stock Company
        TST Telecommunication Technical Service Joint Stock Company
        TT6 Tien Thinh Group Joint Stock Company
        TTB TTBGROUP Joint Stock Company
        TTD Tam Duc Cardiology Hospital Joint Stock Company
        TTG Royal Healthtech TTG joint stock company
        TTN Viet Nam Technology & Telecommunication Joint Stock Company
        TTS Thai Trung Steel Joint stock company
        TTZ Tien Trung Investment Construction And Technology Joint Stock Company
        TUG Haiphong Port Tugboat And Transport Joint Stock Company
        TV1 Power Engineering Consulting Joint Stock Company 1
        TV6 EMA LAND GROUP JOINT STOCK COMPANY
        TVA Thanh Tri Sanitary Ware Joint Stock Company
        TVG Transport Investment and Construction Consultant JSC
        TVH Construction consultation Joint Stock Company for Maritime Building
        TVM Vinacomin Industry Investment Consulting Joint stock Company
        TVN VIET NAM STEEL CORPORATION
        TW3 Central Pharmaceutical JSC No.3
        UCT Can Tho Urban Joint Stock Company
        UDC UDCons Construction Investment Corporation
        UDJ Becamex Urban Development JSC
        UDL DAKLAK Urban and Enviroment Limited Company
        UEM Uong Bi Electric Mechanical Joint Stock Company
        ULG U&I Logistics Corporation
        UMC Nam Dinh Urban Construction Management Joint Stock Company
        UPC Vung Tau Urban and Parks Development JSC
        UPH No.25 Central Pharmaceutical joint stock company
        UPS Up securities joint stock company
        USC Union of Survey and Construction Joint Stock Company
        USD Soc Trang Public Works Joint Stock Company
        UXC UTXI AQUATIC PRODUCTS PROCESSING CORPORATION
        V68 Tuan Anh Trading and Production Invesment Joint Stock Company
        VAF Van Dien Fused Magnesium Phosphate Fertilizer Joint Stock Company
        VAV VIWACO Joint Stock Company
        VBG Vinacomin - Viet Bac Geology Joint Stock Company
        VBH Viettronics Binh Hoa JSC
        VBT Bao Thang Transport Joint Stock Company
        VCE Vinacomin - Construction environment joint stock company
        VCP Vinaconex Power Development and Construction Investment Joint Stock Company
        VCR ITC Investment and Tourism Development Joint Stock Company
        VCT Vinaconexs Construct Consultant JSC
        VCX Yen Binh Cement Joint Stock Company
        VDB Dong Bac Transport And Processing Of Coal Joint Stock Company
        VDG Van Dat Group Joint Stock Company
        VDN VINATEX Danang JSC
        VDT Binh Tay Steel Wire Netting JSC
        VE9 VNECO 9 Investment & Construction JSC
        VEA Vietnam Engine and Agricultural Machinery Corporation
        VEC Vietnam Electronics And Informatics Joint-Stock Corporation
        VEF Vietnam Exhibition Fair Center Joint Stock Company
        VES VinaLiving Group Joint Stock Company
        VET NAVETCO National Veterinary Joint Stock Company
        VFC Vinafco JSC
        VFR Transport and Chartering Corporation
        VGG Viet Tien Garment Joint Stock Company
        VGI Viettel Global Investment Joint Stock Company
        VGL Vingal – Vnsteel Industries Joint Stock Company
        VGR Vip GreenPort Joint Stock Company
        VGT Vietnam National Textile And Garment Group
        VGV Viet Nam National Construction Consultants Corporation - JSC
        VHD VINAHUD Urban and Housing Development Investment JSC
        VHF Vinh Ha Food JSC
        VHG Viet Trung Nam Investment and development joint stock company
        VHH Thanh Dat Investment House Trading JSC
        VIE VITECO Vietnam Telecommunications Technology Joint Stock Company
        VIM Viglacera Mineral Joint Stock Company
        VIN Vinatrans
        VIR Vung Tau Intourco Resort JSC
        VIW Vietnam Water and Environment Investment Corporation
        VKC VKC Holdings Join Stock Company
        VLB BIEN HOA BUILDING MATERIALS PRODUCTION AND CONSTRUCTION JOINT STOCK COMPANY
        VLC Vietnam Livestock Corporation ( VILICO ) – Joint Stock Company
        VLG VIMC Logistics JSC
        VLP Vinh Long Public Works Joint Stock Company
        VLS Công ty cổ phần Sản xuất Thép Việt Long
        VLW Vinh Long Water Supply Joint Stock Company
        VMA Vinacomin Motor Industry JSC
        VMG Vung Tau Petroleum Trading and Service JSC
        VMK VIMARKO JOINT STOCK COMPANY
        VMT Vinatrans Da Nang Joint Stock Company
        VNA VINASHIP Joint Stock Company
        VNB VIET NAM BOOKS JOINT STOCK COMPANY
        VNE Vietnam Electricity Construction Joint Stock Corporation
        VNH Viet Viet Nhat Investment Corporation
        VNI Viet Nam Land Investment Corporation
        VNP Vietnam Plastic Corporation
        VNX Vietnam National Trade Fair and Advertising Company
        VNY Vietnam Veterinary Products Joint Stock Company
        VNZ VNG Group JSC
        VPA VP PETROCHEMICAL TRANSPORT JOINT STOCK COMPANY
        VPC V- Power Investment and Development
        VPR VINAPRINT CORPORATION
        VPW Vinh Phuc No1 Water Supply and Drainage JSC
        VQC Vinacomin Quacontrol JSC
        VRG Viet Nam Rubber Industrial Zone and Urban JSC
        VSE Vietnam Expressway Services JSC
        VSF Vietnam Southern Food Corporation - Joint Stock Company
        VSG South Vietnam Container Shipping Joint Stock Company
        VSN Vissan Joint Stock Company
        VST Vietnam Sea Transport and Chartering Joint Stock Company
        VTA Vitaly Joint Stock Company
        VTD Vietourist Holdings Joint Stock Company
        VTE Vinacap Telecom Electronics Joint Stock Company
        VTG Ba Ria - Vung Tau Tourist Joint Stock Company
        VTI Textile-Garment Import-Export and Prod. Joint Stock Corporation (VINATEXIMEX)
        VTK VIETTEL CONSULTANCY AND SERVICES JOINT STOCK COMPANY
        VTM Vinacomin Transportation and Miner Commuting Service JSC
        VTQ Viet Trung Quang Binh Joint Stock Company
        VTR Vietnam Travel and Marketing Transports Joint Stock Company
        VTX Multi Modal Transport Holding Company
        VUA Stanley Brothers Securities Incorporation
        VUG VIet Uc Seafood Join Stock Company
        VVN Viet Nam Industrial Construction Corporation
        VW3 VIWASEEN3 JOINT STOCK COMPANY
        VWS Vietnam water, sanitation and environment joint stock company
        VXB Ben Tre Construction Material Joint Stock Company
        VXP VETVACO NATIONAL VETERINARY JOINT STOCK COMPANY
        VXT TRANSPORT - WAREHOUSING AND TRADE SERVICE JOINT STOCK COMPANY
        WSB Sai Gon Beer Western JSC
        WTC Vinacomin waterway transport joint stock company
        X26 26 Joint Stock Company
        X77 Thanh An 77 Joint Stock Company
        XDH Hanoi Civil Construction Joint Stock Company
        XHC XuanHoa VietNam JSC
        XLV Song Da Construction & Service Joint Stock Company
        XMC Vinaconex Xuan Mai Concrete & Construction JSC
        XMD Xuan Mai - Dao Tu JSC
        XMP Xuan Minh Hydro Power Joint Stock Company
        XPH Hanoi Soap Joint Stock Company
        YBC Yen Bai Cement and Mineral JSC
        YTC Ho Chi Minh City Medial Import Export Joint Stock Company
        """
}
