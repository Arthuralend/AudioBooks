// Рисует все дизайнерские обложки на одном листе (macOS): CoverSheet out.png
import AppKit
import SwiftUI

let samples: [(String, String)] = [
    ("Атлас тишины", "Вера Лесная"), ("Береговые письма", "Михаил Северин"), ("Город и ветер", "Анна Ветрова"),
    ("Линия сада", "Павел Рощин"), ("Утро начинается раньше", "Ольга Мир"), ("Перевал", "Илья Горин"),
    ("Мятные дни", "Дарья Ким"), ("Преступление и наказание", "Фёдор Достоевский"), ("Ветви", "Нина Лист"),
    ("Мастер и Маргарита", "Михаил Булгаков"), ("Дом с аркой", "Лев Орлов"), ("Дождь в четверг", "Ася Тихая"),
    ("Сто лет одиночества", "Габриэль Гарсиа Маркес"), ("Лестница", "Пётр Седов"), ("Двадцать тысяч лье под водой", "Жюль Верн"),
    ("Солнце мёртвых", "Иван Шмелёв"), ("Краткая история почти всего на свете", "Билл Брайсон"), ("Голос", "Рита Звон"),
    ("Высокогорье", "Олег Тропин"), ("Космос", "Карл Саган"),
]

MainActor.assumeIsolated {
    _ = NSApplication.shared
    let size: CGFloat = 200
    let sheet = VStack(spacing: 24) {
        ForEach(0..<4, id: \.self) { row in
            HStack(alignment: .bottom, spacing: 24) {
                ForEach(0..<5, id: \.self) { col in
                    let i = row * 5 + col
                    VStack(spacing: 6) {
                        GeneratedCover(title: samples[i].0, author: samples[i].1, style: i)
                            .frame(width: size, height: size / GeneratedCover.aspect)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
                        GeneratedCover(title: samples[i].0, author: nil, style: i)
                            .frame(width: 36, height: 36 / GeneratedCover.aspect)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                }
            }
        }
    }
    .padding(30)
    .background(Color(red: 0.96, green: 0.957, blue: 0.93))
    let renderer = ImageRenderer(content: sheet)
    renderer.scale = 1.4
    guard let image = renderer.cgImage,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        print("render failed"); exit(1)
    }
    try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
