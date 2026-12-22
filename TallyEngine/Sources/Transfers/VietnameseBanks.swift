/// A bank that takes instant transfers, and the bank identification number (BIN) a transfer QR code names it by.
public struct VietnameseBank: Equatable, Sendable, Identifiable {
    public let bin: String
    public let name: String
    public var id: String { bin }

    public static func named(byBIN bin: String) -> VietnameseBank? { all.first { $0.bin == bin } }

    /// By name. The list was made by hand on 2026-12-21, and the app never downloads it.
    ///
    /// Verified: every number is listed for that bank, under its current or former name, both in the State Bank of
    /// Vietnam's list of 31 December 2023 (document 1589/NHNN-TT, https://sbv.gov.vn/vi/w/sbv622219) and in the
    /// public directory at https://api.vietqr.io/v2/banks.
    ///
    /// Not verified: that each bank accepts a transfer from a QR code. No code was tried with a banking app. The
    /// directory marks GPBank, Hong Leong Bank, Public Bank, Standard Chartered, UOB, Vikki Bank and VRB as
    /// supporting account lookup but not transfers.
    ///
    /// Left out: CAKE, CIMB, HSBC, KBank, PVcomBank Pay, Timo and Ubank. The numbers the directory gives them aren't
    /// in the State Bank's list, which has another one for CIMB, so nothing confirms where a transfer would go.
    /// E-wallets and mobile money are left out too.
    public static let all: [VietnameseBank] = """
        970425 ABBANK
        970416 ACB
        970405 Agribank
        970409 Bac A Bank
        970438 BaoVietBank
        970418 BIDV
        970454 BVBank (Viet Capital Bank)
        970446 Co-opBank
        970431 Eximbank
        970408 GPBank
        970437 HDBank
        970442 Hong Leong Bank
        970434 Indovina Bank
        970452 KienLongBank
        970462 Kookmin Bank Hanoi
        970463 Kookmin Bank Ho Chi Minh City
        970449 LPBank
        970422 MB Bank
        970414 MBV (formerly OceanBank)
        970426 MSB
        970428 Nam A Bank
        970419 NCB
        970448 OCB
        970430 PGBank
        970439 Public Bank
        970412 PVcomBank
        970403 Sacombank
        970400 Saigonbank
        970429 SCB
        970440 SeABank
        970443 SHB
        970424 Shinhan Bank
        970410 Standard Chartered
        970407 Techcombank
        970423 TPBank
        970458 UOB
        970444 VCBNeo (formerly CB)
        970441 VIB
        970427 VietABank
        970433 VietBank
        970436 Vietcombank
        970415 VietinBank
        970406 Vikki Bank (formerly DongA Bank)
        970432 VPBank
        970421 VRB (Vietnam-Russia Bank)
        970457 Woori Bank
        """.split(separator: "\n").map { line in
        let parts = line.split(separator: " ", maxSplits: 1)
        return VietnameseBank(bin: String(parts[0]), name: String(parts[1]))
    }
}
