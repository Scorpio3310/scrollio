//
//  KeyboardLayoutTableTests.swift
//  ScrollioTests
//
//  The keys Scrollio presses on the keyboard layouts that tell the most, against what macOS
//  itself chose there. The tables were recorded on macOS 26.6 with a menu of a test app: every
//  key was pressed on it with ⌘ and with ⇧⌘ (an American keyboard, an ABC layout beside each).
//  No layout of the Mac the tests run on is asked.
//

import XCTest
@testable import Scrollio_Debug

/// One layout as it was recorded. A layer is what the keys 0 to 50 (without Return, Tab and
/// Space), 93 and 94 type, "∅" for nothing.
private struct RecordedLayout {
    static let codes: [CGKeyCode] = (0...50).filter { ![36, 48, 49].contains($0) } + [93, 94]

    let name: String
    /// What the keys type, and which of them macOS says the menus have for signs.
    let layers: KeyboardLayoutLayers
    /// A sign → the keys that chose a menu's ⌘ and it ("30", "S30" with Shift).
    let chosen: [String: Set<String>]
    /// The same for the letters and digits, turned round: key → its letter.
    let letters: [String: String]

    init(_ name: String, plain: String, shift: String, command: String? = nil, commandShift: String? = nil,
         commandTypesWith latin: String? = nil, written: String, chosen: String, letters: String) {
        func layer(_ text: String) -> [CGKeyCode: String] {
            // (By scalars: the Hebrew layout has a key that types a mark alone, which makes one
            // character with the space in front of it.)
            let typed = text.unicodeScalars.split(separator: " ").map(String.init)
            precondition(typed.count == Self.codes.count, "\(name): \(typed.count) keys")
            return Dictionary(uniqueKeysWithValues: zip(Self.codes, typed)).filter { $0.value != "∅" }
        }
        func pairs(_ text: String) -> [(String, String)] {
            return text.components(separatedBy: " ").map { (String($0.first!), String($0.dropFirst())) }
        }
        self.name = name
        let command = command ?? plain
        var layers = KeyboardLayoutLayers(plain: layer(plain), shift: layer(shift), command: layer(command),
                                          commandShift: layer(commandShift ?? command))
        if let latin {
            layers = layers.withCommand(typing: Self.latin.first { $0.name == latin }!.layers)
            layers.menu = [:]
        }
        for (sign, shown) in pairs(written) {
            let withShift = shown.hasSuffix("⇧")
            layers.menu[sign] = MenuKeyProbe.key(typing: withShift ? String(shown.dropLast()) : shown, withShift: withShift, in: layers)
        }
        self.layers = layers
        self.chosen = Dictionary(uniqueKeysWithValues: pairs(chosen).map { ($0, Set($1.components(separatedBy: ","))) })
        self.letters = pairs(letters).reduce(into: [:]) { found, pair in
            for key in pair.1.components(separatedBy: ",") { found[key] = pair.0 }
        }
    }

    static func named(_ name: String) -> RecordedLayout {
        return all.first { $0.name == name }!
    }

    /// The layout as macOS would be without an answer for its menus.
    var silent: KeyboardLayoutLayers {
        var layers = layers
        layers.menu = [:]
        return layers
    }

    static let all: [RecordedLayout] = latin + [hebrew]

    private static let latin: [RecordedLayout] = [
        RecordedLayout("US",
            plain: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` ∅ ∅",
            shift: "A S D F H G Z X C V ± B Q W E R Y T ! @ # $ ^ % + ( & _ * ) } O U { I P L J \" K : | < ? N M > ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 +S24 -27 `50",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("German",
            plain: "a s d f h g y x c v ^ b q w e r z t 1 2 3 4 6 5 ´ 9 7 ß 8 0 + o u ü i p l j ä k ö # , - n m . < ^ <",
            shift: "A S D F H G Y X C V ° B Q W E R Z T ! \" § $ & % ` ) / ? ( = * O U Ü I P L J Ä K Ö ' ; _ N M : > ° >",
            commandShift: "a s d f h g y x c v ° b q w e r z t 1 2 3 4 6 5 ` 9 7 / 8 0 * o u ü i p l j ä k ö ^ ; _ n m : > ° >",
            written: "[Ö ]Ä ++ -- `<",
            chosen: "[41 ]39 +30 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y6 z16 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("SwissGerman",
            plain: "a s d f h g y x c v § b q w e r z t 1 2 3 4 6 5 ^ 9 7 ' 8 0 ¨ o u ü i p l j ä k ö $ , - n m . < § <",
            shift: "A S D F H G Y X C V ° B Q W E R Z T + \" * ç & % ` ) / ? ( = ! O U è I P L J à K é £ ; _ N M : > ° >",
            written: "[Ö ]Ä +! -- `<",
            chosen: "[41 ]39 +S30 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y6 z16 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("French",
            plain: "q s d f h g w x c v @ b a z e r y t & é \" ' § ( - ç è ) ! à $ o u ^ i p l j ù k m ` ; = n , : < @ <",
            shift: "Q S D F H G W X C V # B A Z E R Y T 1 2 3 4 6 5 _ 9 7 ° 8 0 * O U ¨ I P L J % K M £ . + N ? / > # >",
            commandShift: "Q S D F H G W X C V # B A Z E R Y T 1 2 3 4 6 5 _ 9 7 ° 8 0 * O U ¨ I P L J % K M £ . + N ? / > # >",
            written: "[^ ]$ ++ -- `<",
            chosen: "[33 ]30 +S44 -24 `50,94",
            letters: "a12 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m41 n45 o31 p35 q0 r15 s1 t17 u32 v9 w6 x7 y16 z13 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Belgian",
            plain: "q s d f h g w x c v @ b a z e r y t & é \" ' § ( - ç è ) ! à $ o u ^ i p l j ù k m ` ; = n , : < @ <",
            shift: "Q S D F H G W X C V # B A Z E R Y T 1 2 3 4 6 5 _ 9 7 ° 8 0 * O U ¨ I P L J % K M £ . + N ? / > # >",
            commandShift: "Q S D F H G W X C V # B A Z E R Y T 1 2 3 4 6 5 _ 9 7 ° 8 0 * O U ¨ I P L J % K M £ . + N ? / > # >",
            written: "[^ ]$ ++ -- `<",
            chosen: "[33 ]30 +S44 -24 `50,94",
            letters: "a12 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m41 n45 o31 p35 q0 r15 s1 t17 u32 v9 w6 x7 y16 z13 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Slovenian",
            plain: "a s d f h g z x c v “ b q w e r y t 1 2 3 4 6 5 + 9 7 / 8 0 đ o u š i p l j ć k č ž , - n m . < “ <",
            shift: "A S D F H G Z X C V ” B Q W E R Y T ! \" # $ & % * ) ' ? ( = Đ O U Š I P L J Ć K Č Ž ; _ N M : > ” >",
            written: "[Š ]Đ ++ -- `<",
            chosen: "[33 ]30 +24 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Spanish-ISO",
            plain: "a s d f h g z x c v º b q w e r y t 1 2 3 4 6 5 ¡ 9 7 ' 8 0 + o u ` i p l j ´ k ñ ç , - n m . < º <",
            shift: "A S D F H G Z X C V ª B Q W E R Y T ! \" · $ & % ¿ ) / ? ( = * O U ^ I P L J ¨ K Ñ Ç ; _ N M : > ª >",
            written: "[Ñ ]´ ++ -- `<",
            chosen: "[41 ]39 +30 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Italian-Pro",
            plain: "a s d f h g z x c v \\ b q w e r y t 1 2 3 4 6 5 ì 9 7 ' 8 0 + o u è i p l j à k ò ù , - n m . < \\ <",
            shift: "A S D F H G Z X C V | B Q W E R Y T ! \" £ $ & % ^ ) / ? ( = * O U é I P L J ° K ç § ; _ N M : > | >",
            written: "[Ò ]À ++ -- `<",
            chosen: "[41 ]39 +30 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Swedish-Pro",
            plain: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 ´ 9 7 + 8 0 ¨ o u å i p l j ä k ö ' , - n m . < § <",
            shift: "A S D F H G Z X C V ° B Q W E R Y T ! \" # € & % ` ) / ? ( = ^ O U Å I P L J Ä K Ö * ; _ N M : > ° >",
            written: "[Ö ]Ä ++ -- `<",
            chosen: "[41 ]39 +27 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Danish",
            plain: "a s d f h g z x c v $ b q w e r y t 1 2 3 4 6 5 ´ 9 7 + 8 0 ¨ o u å i p l j ø k æ ' , - n m . < $ <",
            shift: "A S D F H G Z X C V § B Q W E R Y T ! \" # € & % ` ) / ? ( = ^ O U Å I P L J Ø K Æ * ; _ N M : > § >",
            written: "[Æ ]Ø ++ -- `<",
            chosen: "[41 ]39 +27 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Norwegian",
            plain: "a s d f h g z x c v ' b q w e r y t 1 2 3 4 6 5 ´ 9 7 + 8 0 ¨ o u å i p l j æ k ø @ , - n m . < ' <",
            shift: "A S D F H G Z X C V § B Q W E R Y T ! \" # $ & % ` ) / ? ( = ^ O U Å I P L J Æ K Ø * ; _ N M : > § >",
            written: "[Ø ]Æ ++ -- `<",
            chosen: "[41 ]39 +27 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Portuguese",
            plain: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 + 9 7 ' 8 0 ´ o u º i p l j ~ k ç \\ , - n m . < § <",
            shift: "A S D F H G Z X C V ± B Q W E R Y T ! \" # $ & % * ) / ? ( = ` O U ª I P L J ^ K Ç | ; _ N M : > ± >",
            written: "[Ç ]~ ++ -- `<",
            chosen: "[41 ]39 +24 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Czech",
            plain: "a s d f h g y x c v < b q w e r z t + ě š č ž ř ' í ý = á é ) o u ú i p l j § k ů ¨ , - n m . \\ < \\",
            shift: "A S D F H G Y X C V > B Q W E R Z T 1 2 3 4 6 5 ˇ 9 7 % 8 0 ( O U / I P L J ! K \" ` ? _ N M : | > |",
            commandShift: "A S D F H G Y X C V > B Q W E R Z T 1 2 3 4 6 5 ˇ 9 7 % 8 0 ( O U / I P L J ! K \" ` ? _ N M : | > |",
            written: "[Ú ]) +% -- `¨",
            chosen: "[33 ]30 +S27 -44 `42",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y6 z16 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("PolishPro",
            plain: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` § `",
            shift: "A S D F H G Z X C V £ B Q W E R Y T ! @ # $ ^ % + ( & _ * ) } O U { I P L J \" K : | < ? N M > ~ £ ~",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 +S24 -27 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Polish",
            plain: "a s d f h g y x c v ^ b q w e r z t 1 2 3 4 6 5 [ 9 7 ż 8 0 ( o u ó i p l j ą k ł ; . - n m , < ^ <",
            shift: "A S D F H G Y X C V * B Q W E R Z T § % ! ? = + ] / : Ż _ \" ) O U ź I P L J ę K Ł $ ś ć N M ń > * >",
            written: "[Ó ]( +] -- `<",
            chosen: "[33 ]30 +S24 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y6 z16 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Hungarian",
            plain: "a s d f h g y x c v 0 b q w e r z t 1 2 3 4 6 5 ó 9 7 ü 8 ö ú o u ő i p l j á k é ű , - n m . í 0 í",
            shift: "A S D F H G Y X C V § B Q W E R Z T ' \" + ! / % Ó ) = Ü ( Ö Ú O U Ő I P L J Á K É Ű ? _ N M : Í § Í",
            written: "[Ő ]Ú +Ó⇧ -- `Í",
            chosen: "[33 ]30 +S24 -44 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y6 z16 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Turkish",
            plain: "u i e a t ü j ö v c § ç f g ğ ı d o 1 2 3 4 6 5 q 9 7 x 8 0 > h r ; n p l k ş m y = b , z s . w § w",
            shift: "U İ E A T Ü J Ö V C ± Ç F G Ğ I D O ! * \" ' / ( Q % ) X _ : < H R $ N P L K Ş M Y + B - Z S ? W ± W",
            written: "[Ğ ]I ++ -Ş `<",
            chosen: "[14 ]1 +S42 -39 `S30",
            letters: "a3 b43 c9 d16 e2 f12 g13 h31 i1 j6 k38 l37 m40 n34 o17 p35 q24 r32 s46 t4 u0 v8 w50,94 x27 y41 z45 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Turkish-Standard",
            plain: "u i e a t ü j ö v c + ç f g ğ ı d o 1 2 3 4 6 5 - 9 7 / 8 0 w h r q n p l k ş m y x b , z s . + + +",
            shift: "U İ E A T Ü J Ö V C * Ç F G Ğ I D O ! \" ^ $ & % _ ) ' ? ( = W H R Q N P L K Ş M Y X B ; Z S : * * *",
            written: "[Ğ ]I ++ -- `Ö",
            chosen: "[14 ]1 +10,50,93,94 -24 `7",
            letters: "a3 b43 c9 d16 e2 f12 g13 h31 i1 j6 k38 l37 m40 n34 o17 p35 q33 r32 s46 t4 u0 v8 w30 x42 y41 z45 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Turkish-QWERTY-PC",
            plain: "a s d f h g z x c v \" b q w e r y t 1 2 3 4 6 5 - 9 7 * 8 0 ü o u ğ ı p l j i k ş , ö . n m ç < \" <",
            shift: "A S D F H G Z X C V é B Q W E R Y T ! ' ^ + & % _ ) / ? ( = Ü O U Ğ I P L J İ K Ş ; Ö : N M Ç > é >",
            written: "[Ğ ]Ü +: -- `<",
            chosen: "[33 ]30 +S44 -24 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i39 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Dvorak",
            plain: "a o e u d i ; q j k § x ' , . p f y 1 2 3 4 6 5 ] 9 7 [ 8 0 = r g / c l n h - t s \\ w z b m v ` ∅ ∅",
            shift: "A O E U D I : Q J K ± X \" < > P F Y ! @ # $ ^ % } ( & { * ) + R G ? C L N H _ T S | W Z B M V ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[27 ]24 +S30 -39 `50",
            letters: "a0 b45 c34 d4 e2 f16 g32 h38 i5 j8 k9 l35 m46 n37 o1 p15 q7 r31 s41 t40 u3 v47 w43 x11 y17 z44 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Dvorak-Left",
            plain: "- k c d h t ' x g v § w ; q b y r u [ ] / p m f 1 4 l 2 j 3 = . s 5 o 6 z e 7 a 8 \\ , 9 n i 0 ` ∅ ∅",
            shift: "_ K C D H T \" X G V ± W : Q B Y R U { } ? P M F ! $ L @ J # + > S % O ^ Z E & A * | < ( N I ) ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[18 ]19 +S30 -0 `50",
            letters: "a40 b14 c2 d3 e38 f23 g8 h4 i46 j28 k1 l26 m22 n45 o34 p21 q13 r16 s32 t5 u17 v9 w11 x7 y15 z37 124 227 329 425 533 635 739 841 944 047"),
        RecordedLayout("DVORAK-QWERTYCMD",
            plain: "a o e u d i ; q j k § x ' , . p f y 1 2 3 4 6 5 ] 9 7 [ 8 0 = r g / c l n h - t s \\ w z b m v ` ∅ ∅",
            shift: "A O E U D I : Q J K ± X \" < > P F Y ! @ # $ ^ % } ( & { * ) + R G ? C L N H _ T S | W Z B M V ~ ∅ ∅",
            command: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` ∅ ∅",
            commandShift: "a s d f h g z x c v ± b q w e r y t ! @ # $ ^ % + ( & _ * ) } o u { i p l j \" k : | < ? n m > ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 +S24 -27 `50",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Colemak",
            plain: "a r s t h d z x c v § b q w f p j g 1 2 3 4 6 5 = 9 7 - 8 0 ] y l [ u ; i n ' e o \\ , / k m . ` ∅ ∅",
            shift: "A R S T H D Z X C V ± B Q W F P J G ! @ # $ ^ % + ( & _ * ) } Y L { U : I N \" E O | < ? K M > ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 +S24 -27 `50",
            letters: "a0 b11 c8 d5 e40 f14 g17 h4 i37 j16 k45 l32 m46 n38 o41 p15 q12 r1 s2 t3 u34 v9 w13 x7 y31 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Russian",
            plain: "ф ы в а р п я ч с м > и й ц у к н е 1 2 3 4 6 5 = 9 7 - 8 0 ъ щ г х ш з д о э л ж ё б / т ь ю ] > ]",
            shift: "Ф Ы В А Р П Я Ч С М < И Й Ц У К Н Е ! \" № % , : + ( . _ ; ) Ъ Щ Г Х Ш З Д О Э Л Ж Ё Б ? Т Ь Ю [ < [",
            command: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` § `",
            commandShift: "A S D F H G Z X C V ± B Q W E R Y T ! @ # $ ^ % + ( & _ * ) } O U { I P L J \" K : | < ? N M > ~ ± ~",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 +S24 -27 `50,94",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("Lithuanian-LST1582",
            plain: "a s d š h g z ū c v ` b ą ž e r y t ! - / ; , : x ( . ? = ) w o u į i p l j ė k ų q č ę n m f ` ∅ ∅",
            shift: "A S D Š H G Z Ū C V ~ B Ą Ž E R Y T 1 2 3 4 6 5 X 9 7 + 8 0 W O U Į I P L J Ė K Ų Q Č Ę N M F ~ ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "+S27 -19 `10,50",
            letters: "a0 b11 c8 d2 e14 f47 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q42 r15 s1 t17 u32 v9 w30 x24 y16 z6 1S18 2S19 3S20 4S21 5S23 6S22 7S26 8S28 9S25 0S29"),
        RecordedLayout("InuttitutNunavik",
            plain: "ᖑ ᐅ ᖁ ᑯ ᓱ ᑐ ᖓ ᐊ ᖃ ᑲ § ᑕ ᖏ ᐃ ᕿ ᑭ ᓯ ᑎ ᖕ ᑉ ᕐ ᒃ ᖅ ᑦ ᒡ ᓪ ᒻ - ᓐ ᔾ [ ᓕ ᒥ ᕕ ᓂ ᔨ ᓗ ᒧ ' ᓄ ; \\ , ᔭ ᓴ ᒪ . ` ∅ ∅",
            shift: "ᒍ ᐳ ᕈ / ) ( ᒐ ᐸ ᕋ ? ± ÷ ᒋ ᐱ ᕆ $ × + 1 2 3 4 6 5 ᔅ 9 7 _ 8 0 ] ᕷ = ᕝ ∅ ᕹ ᕵ ᔪ ᕻ ᕗ : | ' ᕙ ᓇ ᓚ \" ~ ∅ ∅",
            command: "a s d f h g z x c v § b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` ∅ ∅",
            written: "[[ ]] ++ -- ``",
            chosen: "[33 ]30 -27 `50",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("French-PC",
            plain: "q s d f h g w x c v ² b a z e r y t & é \" ' - ( = ç è ) _ à $ o u ^ i p l j ù k m * ; ! n , : < ² <",
            shift: "Q S D F H G W X C V > B A Z E R Y T 1 2 3 4 6 5 + 9 7 ° 8 0 £ O U ¨ I P L J % K M μ . § N ? / > > >",
            commandShift: "Q S D F H G W X C V > B A Z E R Y T 1 2 3 4 6 5 + 9 7 ° 8 0 £ O U ¨ I P L J % K M μ . § N ? / > > >",
            written: "[^ ]$ ++ -) `<",
            chosen: "[33 ]30 +S24 -27 `50,94",
            letters: "a12 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m41 n45 o31 p35 q0 r15 s1 t17 u32 v9 w6 x7 y16 z13 118 219 320 421 523 622 726 828 925 029"),
        RecordedLayout("LatinAmerican",
            plain: "a s d f h g z x c v | b q w e r y t 1 2 3 4 6 5 ¿ 9 7 ' 8 0 + o u ´ i p l j { k ñ } , - n m . | | |",
            shift: "A S D F H G Z X C V ° B Q W E R Y T ! \" # $ & % ¡ ) / ? ( = * O U ¨ I P L J [ K Ñ ] ; _ N M : ° ° °",
            commandShift: "A S D F H G Z X C V ° B Q W E R Y T ! \" # $ & % ¡ ) / ? ( = * O U ¨ I P L J [ K Ñ ] ; _ N M : ° ° °",
            written: "[{ ]} ++ -- `<",
            chosen: "[39 ]42 +30 -44",
            letters: "a0 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m46 n45 o31 p35 q12 r15 s1 t17 u32 v9 w13 x7 y16 z6 118 219 320 421 523 622 726 828 925 029"),
    ]

    /// Hebrew beside French: ⌘ types with the French layout.
    private static let hebrew = RecordedLayout("Hebrew beside French",
        plain: "ש ד ג כ י ע ז ס ב ה ∅ נ / ׳ ק ר ט א 1 2 3 4 6 5 = 9 7 - 8 0 [ ם ו ] ן פ ך ח , ל ף ֿ ת . מ צ ץ ; ¥ ;",
        shift: "שׁ ∅ „ ∅ ∅ ∅ ∅ ∅ לֹ ∅ ∅ ∅ ∅ ∅ ∅ ∅ ∅ ∅ ! @ # $ ^ % + ) ₪ _ * ( { ∅ וֹ } ∅ ∅ ∅ ∅ ״ לֹ : | > ? ∅ ∅ < ~ | ~",
        command: "a s d f h g z x c v ∅ b q w e r y t 1 2 3 4 6 5 = 9 7 - 8 0 ] o u [ i p l j ' k ; \\ , / n m . ` § `",
        commandShift: "A S D F H G Z X C V ∅ B Q W E R Y T ! @ # $ ^ % + ( & _ * ) } O U { I P L J \" K : | < ? N M > ~ ± ~",
        commandTypesWith: "French",
        written: "[[ ]] ++ -- ``",
        chosen: "+S44 -24 `42",
        letters: "a12 b11 c8 d2 e14 f3 g5 h4 i34 j38 k40 l37 m41 n45 o31 p35 q0 r15 s1 t17 u32 v9 w6 x7 y16 z13 1S18 2S19 3S20 4S21 5S23 6S22 7S26 8S28 9S25 0S29")
}

/// A layout for `KeyboardLayoutKeys`.
private struct FixedLayers: KeyboardLayoutSource {
    let layers: KeyboardLayoutLayers
    func currentLayoutID() -> String? { return "recorded" }
    func currentLayers(askingTheMenu: Bool) -> KeyboardLayoutLayers? { return layers }
}

final class KeyboardLayoutTableTests: XCTestCase {

    private typealias Sent = (action: String, character: String?, key: MenuKey)

    /// Everything Scrollio sends with ⌘ on a layout, but the arrows, Tab, Space, Esc and Delete:
    /// the listed shortcuts, Next Window with the standard keys of other languages of macOS,
    /// Back and Forward in Finder, and the thumb wheel's zoom.
    private func sent(on layers: KeyboardLayoutLayers) -> [Sent] {
        let keys = KeyboardLayoutKeys(layout: FixedLayers(layers: layers))
        var sent: [Sent] = []
        for (name, shortcut) in SystemShortcut.allShortcuts
        where shortcut.modifiers.contains(.command) && shortcut.code < SystemShortcut.gestureEventCode
            && !KeyboardLayoutKeys.recordedOnly.contains(name) {
            guard let character = KeyboardLayoutLayers.us.plain[shortcut.code], let combination = keys.combination(for: shortcut) else { continue }
            let addsShift = combination.modifiers.contains(.maskShift) && !shortcut.modifiers.contains(.shift)
            sent.append((name, character, MenuKey(code: combination.code, withShift: addsShift)))
        }
        for character in ["`", "´", "<", "@"] {
            guard let next = keys.combination(typing: character, modifiers: .maskCommand, usual: 50, cyclesWindows: true) else { continue }
            sent.append(("nextWindow by \(character)", nil, MenuKey(code: next.code, withShift: next.modifiers.contains(.maskShift))))
        }
        let backForward = BackForwardKeys(layers: { layers }), zoom = AppZoomKeys(layers: { layers })
        let found: [(String, String, MenuKey?)] = [
            ("navigateBack", "[", backForward.key(for: "navigateBack", inApp: "com.apple.finder")),
            ("navigateForward", "]", backForward.key(for: "navigateForward", inApp: "com.apple.finder")),
            ("wheel zooms in", "+", zoom.key(zoomingIn: true)), ("wheel zooms out", "-", zoom.key(zoomingIn: false)),
        ]
        return sent + found.compactMap { name, character, key in key.map { (name, character, $0) } }
    }

    private func written(_ key: MenuKey) -> String { return (key.withShift ? "S" : "") + "\(key.code)" }

    /// The worst there was: ⌘W for Next Window and ⌘X for the zoom on Turkish F, ⌘1 for the
    /// zoom on Czech, ⌘Q for Back on Turkish-Standard. Whether macOS says which keys the
    /// menus have or not, no action presses the shortcut of another letter or digit.
    func testNoActionPressesTheShortcutOfAnotherLetterOrDigit() {
        for layout in RecordedLayout.all {
            for (answer, layers) in [("answered", layout.layers), ("silent", layout.silent)] {
                for (action, character, key) in sent(on: layers) {
                    guard let letter = layout.letters[written(key)] else { continue }
                    XCTAssertEqual(letter, character, "\(layout.name), \(answer): \(action) with \(written(key)) is ⌘\(letter)")
                }
            }
        }
    }

    /// What was recorded is what is sent, on every layout: ⌥⌘ with the US "=" or "-" key is
    /// stored as an action no menu offers and keeps that key, and a recorded key is told as a
    /// listed shortcut only when that one sends the same.
    func testARecordedShortcutKeepsItsKey() throws {
        let zoom = try ["zoomIn", "zoomOut"].map { try XCTUnwrap(SystemShortcut.getShortcut(named: $0)) }
        for layout in RecordedLayout.all {
            for layers in [layout.layers, layout.silent] {
                let keys = KeyboardLayoutKeys(layout: FixedLayers(layers: layers))
                for shortcut in zoom {
                    let sent = try XCTUnwrap(keys.combination(for: shortcut), "\(layout.name): \(shortcut.identifier)")
                    XCTAssertEqual(sent.code, shortcut.code, "\(layout.name): \(shortcut.identifier)")
                    XCTAssertEqual(sent.modifiers.rawValue, UInt64(shortcut.modifiers.rawValue), layout.name)
                }
                for shortcut in SystemShortcut.allShortcuts.values where shortcut.code < SystemShortcut.gestureEventCode {
                    guard let told = keys.keyCode(for: shortcut) else { continue }
                    let sent = keys.combination(for: shortcut)
                    XCTAssertEqual(sent?.code, told, "\(layout.name): \(shortcut.identifier)")
                    XCTAssertEqual(sent?.modifiers.rawValue, UInt64(shortcut.modifiers.rawValue), "\(layout.name): \(shortcut.identifier)")
                }
            }
        }
    }

    /// A shortcut of the user's on the number row of a French keyboard is stored with what the
    /// key types ("é"), which no other key does.
    func testAShortcutSetOnTheNumberRowKeepsItsKey() {
        let keys = KeyboardLayoutKeys(layout: FixedLayers(layers: RecordedLayout.named("French").layers))
        let sent = keys.combination(typing: "é", modifiers: [.maskCommand, .maskAlternate], usual: 19)
        XCTAssertEqual(sent?.code, 19)
        XCTAssertEqual(sent?.modifiers, [.maskCommand, .maskAlternate])
    }

    /// Back, Forward and the zoom press a key that chose the menu's item when it was pressed.
    func testTheKeysOfSignsAreThoseThatChoseTheMenusItem() {
        // Where a layout has no key for it, the arrows are pressed, or nothing.
        let without: [String: Set<String>] = [
            "Turkish": ["navigateForward"], "Turkish-Standard": ["navigateForward"],
            "Lithuanian-LST1582": ["navigateBack", "navigateForward"], "InuttitutNunavik": ["wheel zooms in"],
            "Hebrew beside French": ["navigateBack", "navigateForward"],
        ]
        for layout in RecordedLayout.all {
            let found = sent(on: layout.layers)
            for (action, sign) in [("navigateBack", "["), ("navigateForward", "]"), ("wheel zooms in", "+"), ("wheel zooms out", "-")] {
                let key = found.first { $0.action == action && $0.character == sign }?.key
                if without[layout.name]?.contains(action) == true {
                    // (The zoom in of Inuktitut is ⌘=, which its menus do not take for ⌘+.)
                    XCTAssertTrue(key == nil || layout.name == "InuttitutNunavik", "\(layout.name): \(action)")
                    continue
                }
                guard let key else { XCTFail("\(layout.name): no key for \(action)"); continue }
                // (⌘= is taken for ⌘+ only where the layout types Latin letters itself.)
                let isEquals = sign == "+" && !key.withShift && layout.layers.command[key.code] == "="
                    && KeyboardLayoutLayers.key(typing: "a", in: layout.layers.plain) != nil
                XCTAssertTrue(layout.chosen[sign]?.contains(isEquals ? "S\(key.code)" : written(key)) ?? false,
                              "\(layout.name): \(action) with \(written(key))")
            }
        }
    }

    /// Next Window as it was found by pressing key after key on macOS 27, in English, with a
    /// window behind: the keys of macOS's own ⌘`. The layouts without one get the key the
    /// menus have for "Cycle Through Windows".
    func testNextWindowHasTheKeyThatChangedTheWindow() {
        let changed = [
            "US": "50", "SwissGerman": "S24", "French": "42", "Belgian": "42", "Spanish-ISO": "33", "Swedish-Pro": "S24",
            "Danish": "S24", "Norwegian": "S24", "Portuguese": "S30", "Czech": "S42", "PolishPro": "50", "Dvorak": "50", "Russian": "50",
        ]
        let inTheMenusOnly = ["German": "50", "Slovenian": "50", "Italian-Pro": "50", "Hungarian": "50", "Turkish-QWERTY-PC": "50", "Turkish": "S30"]
        for (name, key) in changed.merging(inTheMenusOnly, uniquingKeysWith: { $1 }) {
            guard let layout = RecordedLayout.all.first(where: { $0.name == name }) else { XCTFail(name); continue }
            XCTAssertEqual(sent(on: layout.layers).first { $0.action == "nextWindow" }.map { written($0.key) }, key, name)
        }
        XCTAssertNil(sent(on: RecordedLayout.named("LatinAmerican").layers).first { $0.action == "nextWindow" }, "no key at all")
    }

    // MARK: The layout in use

    /// It is read once per layout. The menu is asked until macOS answers, and a missing
    /// answer is not kept: it used to stay until the next change of the layout.
    func testTheLayoutIsReadOnceAndAMissingAnswerIsAskedForAgain() {
        var id: String? = "US", reads = 0, asked = 0
        var answer: [String: MenuKey] = [:]
        let inUse = KeyboardLayoutInUse(id: { id }, read: { reads += 1; return .us }, menuKeys: { _ in asked += 1; return answer })
        XCTAssertEqual(inUse.layers(askingTheMenu: false)?.menu, [:])
        XCTAssertEqual([reads, asked], [1, 0], "the letters need no menu")
        XCTAssertNotNil(inUse.layers())
        answer = ["[": MenuKey(code: 33)]
        XCTAssertEqual(inUse.layers()?.menu, answer)
        XCTAssertEqual(inUse.layers()?.menu, answer)
        XCTAssertEqual(inUse.layers(askingTheMenu: false)?.menu, answer)
        XCTAssertEqual([reads, asked], [1, 2], "asked again without an answer, then never")
        id = "German"
        XCTAssertNotNil(inUse.layers())
        XCTAssertEqual([reads, asked], [2, 3])
        id = nil
        XCTAssertNil(inUse.layers(), "no layout")
        // Off the main thread nothing is asked: the layout read last.
        id = "French"
        let read = expectation(description: "read")
        DispatchQueue.global().async {
            XCTAssertEqual(inUse.layers()?.menu, answer)
            read.fulfill()
        }
        wait(for: [read], timeout: 5)
        XCTAssertEqual([reads, asked], [2, 3])
    }

    /// What a menu item answers is taken for what it is, or not at all.
    func testAnOddAnswerOfAMenuItemIsNone() {
        func answer(_ character: Any?, _ modifiers: Any?) -> String? {
            return MenuKeyProbe.written(character: character, modifiers: modifiers).map { $0.character + ($0.withShift ? "⇧" : "") }
        }
        XCTAssertEqual(answer("Ö", NSNumber(value: 0)), "Ö")
        XCTAssertEqual(answer("!", NSNumber(value: 1)), "!⇧")
        XCTAssertEqual(answer("!", NSNumber(value: 1 | 2 | 8)), "!⇧")
        for nothing in [nil, "", NSNull(), 7, ["Ö"], NSAttributedString(string: "Ö")] as [Any?] {
            XCTAssertNil(answer(nothing, NSNumber(value: 0)), "\(String(describing: nothing))")
        }
        for modifiers in [nil, "1", NSNull(), [1]] as [Any?] {
            XCTAssertEqual(answer("Ö", modifiers), "Ö", "\(String(describing: modifiers))")
        }
        XCTAssertEqual(answer("Ö", NSNumber(value: -2)), "Ö")
        XCTAssertEqual(answer("Ö", NSNumber(value: Int64.max - 1)), "Ö")
        XCTAssertEqual(answer("Ö", NSNumber(value: 1.5e300))?.first, "Ö", "a number that fits nowhere")
    }
}
