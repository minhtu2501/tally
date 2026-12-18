/// A coin Tally recognizes, with its reviewed identity at each price source.
public struct Coin: Equatable, Sendable {
    public let symbol: String
    public let coinGeckoID: String
    /// The coin's key in the daily currency-api table, or nil when that table lacks the coin. The table
    /// is keyed by symbol only, so a key is listed here after comparing its price with CoinGecko.
    let dailyTableKey: String?

    /// Shown when the pointer rests on a result that is blank for want of a price.
    var missingPriceReason: String {
        "No price for \(symbol) yet. " + (dailyTableKey == nil
            ? "It comes only from CoinGecko, so Tally needs to be online, and it isn’t kept after you quit."
            : "Tally needs to be online to get one.")
    }
}

/// The fixed list of supported coins. Symbols are not unique across the crypto market, so every
/// CoinGecko ID below was checked by hand; never derive one from a symbol.
///
/// A symbol must not be an ISO 4217 code or a unit. MNT (Mantle) is left out because it is the
/// Mongolian tugrik.
public enum CoinCatalog {
    public static let coins: [Coin] = [
        coin("BTC", "bitcoin"),
        coin("ETH", "ethereum"),
        coin("USDT", "tether"),
        coin("USDC", "usd-coin"),
        coin("BNB", "binancecoin"),
        coin("XRP", "ripple"),
        coin("SOL", "solana"),
        coin("TRX", "tron"),
        coin("DOGE", "dogecoin"),
        coin("ADA", "cardano"),
        coin("HYPE", "hyperliquid", inDailyTable: false),
        coin("ZEC", "zcash"),
        coin("LEO", "leo-token"),
        coin("XMR", "monero"),
        coin("LINK", "chainlink"),
        coin("XLM", "stellar"),
        coin("DAI", "dai"),
        coin("BCH", "bitcoin-cash"),
        coin("LTC", "litecoin"),
        coin("NEAR", "near"),
        coin("AVAX", "avalanche-2"),
        coin("UNI", "uniswap"),
        coin("SUI", "sui"),
        // CoinGecko now lists Toncoin as "Gram (prev. Toncoin)" under the same ID.
        coin("TON", "the-open-network", inDailyTable: false),
        coin("HBAR", "hedera-hashgraph"),
        coin("CRO", "crypto-com-chain"),
        coin("SHIB", "shiba-inu"),
        coin("PEPE", "pepe"),
        coin("TAO", "bittensor", inDailyTable: false),
        coin("QNT", "quant-network"),
        coin("OKB", "okb"),
        coin("PAXG", "pax-gold"),
        coin("XAUT", "tether-gold"),
        coin("ENA", "ethena", inDailyTable: false),
        coin("AAVE", "aave"),
        coin("ONDO", "ondo-finance", inDailyTable: false),
        coin("DOT", "polkadot"),
        coin("ALGO", "algorand"),
        coin("WLD", "worldcoin-wld", inDailyTable: false),
        coin("BGB", "bitget-token", inDailyTable: false),
        coin("ICP", "internet-computer"),
        coin("ETC", "ethereum-classic"),
        coin("ARB", "arbitrum"),
        coin("POL", "polygon-ecosystem-token"),
        coin("KAS", "kaspa"),
        coin("ATOM", "cosmos"),
        coin("RENDER", "render-token", inDailyTable: false),
        coin("INJ", "injective-protocol"),
        coin("FIL", "filecoin"),
        coin("APT", "aptos"),
        coin("OP", "optimism"),
        coin("STX", "blockstack"),
    ]

    private static let bySymbol = Dictionary(uniqueKeysWithValues: coins.map { ($0.symbol, $0) })

    static func coin(for symbol: String) -> Coin? { bySymbol[symbol] }

    /// True for an exact, uppercase symbol such as `BTC`.
    public static func isCoin(_ symbol: String) -> Bool { bySymbol[symbol] != nil }

    private static func coin(_ symbol: String, _ id: String, inDailyTable: Bool = true) -> Coin {
        Coin(symbol: symbol, coinGeckoID: id, dailyTableKey: inDailyTable ? symbol.lowercased() : nil)
    }
}
