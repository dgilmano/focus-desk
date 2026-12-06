#if DEBUG
import Foundation
import FocusDeskCore
import SwiftData

/// The approved Flow mockup as native UI, with a separate in-memory workspace.
/// No production database, account preferences, or task selection is used.
@MainActor
enum FlowPreview {
    static var isActive: Bool { ProcessInfo.processInfo.arguments.contains("--flow-preview") }

    static let preferences: UserDefaults = {
        let defaults = UserDefaults(suiteName: "com.focusdesk.flow-preview.\(UUID().uuidString)")!
        defaults.register(defaults: [
            "currentTaskID": sampleID(2).uuidString,
            "deskTaskViewMode": "flow",
            "previewDeskTaskViewMode": "flow",
            "sidebarWidth": 174.0,
            "isDarkTheme": ProcessInfo.processInfo.arguments.contains("--flow-preview-dark")
        ])
        // An explicit value in this isolated suite takes precedence over registration
        // defaults supplied by AppStorage while SwiftUI constructs the app and its views.
        defaults.set(ProcessInfo.processInfo.arguments.contains("--flow-preview-dark"), forKey: "isDarkTheme")
        return defaults
    }()

    private static func sampleID(_ index: Int) -> UUID {
        UUID(uuid: (0xF0, 0xC0, 0xDE, 0xF1, 0x11, 0xED, 0x42, 0x17, 0xAB, 0x04, 0, 0, 0, 0, 0, UInt8(index)))
    }

    static func seed(container: ModelContainer, now: Date = Date()) throws {
        let context = container.mainContext
        let categories = [
            ActivityCategory(name: "Work", colorName: "blue", symbol: "briefcase", sortOrder: 0),
            ActivityCategory(name: "Study", colorName: "purple", symbol: "book", sortOrder: 1),
            ActivityCategory(name: "Life", colorName: "orange", symbol: "house", sortOrder: 2),
            ActivityCategory(name: "Rest", colorName: "green", symbol: "cup.and.saucer", sortOrder: 3),
            ActivityCategory(name: "Other", colorName: "gray", symbol: "ellipsis", sortOrder: 4)
        ]
        for category in categories { context.insert(category) }
        let totalSeconds = Double(projects.flatMap(\.tasks).reduce(0) { $0 + $1.timer }) * 60
        let startOfDay = Calendar.current.startOfDay(for: now)
        // Early in the morning there may not be nine hours to record. Keep the ledger
        // non-overlapping and in the past; the full sample durations appear later in the day.
        let scale = min(1, max(0, now.timeIntervalSince(startOfDay) - 60) / totalSeconds)
        var cursor = now.addingTimeInterval(-60 - totalSeconds * scale)
        cursor = max(startOfDay, cursor)
        var order = 0
        let nested = ProcessInfo.processInfo.arguments.contains("--flow-preview-nested")
        for (projectIndex, project) in projects.enumerated() {
            context.insert(DeskProject(name: project.name))
            let parentID = sampleID(order)
            for (sampleIndex, sample) in project.tasks.enumerated() {
                let task = FocusTask(id: sampleID(order), title: sample.title,
                                     createdAt: now.addingTimeInterval(-86400), updatedAt: now,
                                     sortOrder: order, nextStep: sample.next)
                task.projectName = project.name
                if nested && (sampleIndex == 1 || sampleIndex == 2) {
                    task.parentTaskID = parentID
                }
                task.dailyGoalMinutes = sample.goal
                task.tagRecords = [TaskTagRecord(name: projectIndex == 0 ? "Развитие" : projectIndex == 1 ? "Продукт" : projectIndex == 2 ? "Работа" : "Личное", colorName: "gray")]
                context.insert(task)
                if sample.timer > 0, scale > 0 {
                    let end = cursor.addingTimeInterval(Double(sample.timer) * 60 * scale)
                    let category = categories[projectIndex == 0 ? 1 : projectIndex == 3 ? 2 : 0]
                    context.insert(ActivityInterval(categoryID: category.id, start: cursor, end: end,
                                                    taskID: task.id, taskTitle: task.title))
                    cursor = end
                }
                if sample.manual > 0 {
                    context.insert(ManualTaskTime(taskID: task.id, day: ManualTaskTime.dayKey(for: now),
                                                  minutes: sample.manual))
                }
                order += 1
            }
        }
        try context.save()
    }

    private struct Project {
        let name: String
        let tasks: [Sample]
    }

    private struct Sample {
        let title: String
        let next: String
        let goal: Int
        let timer: Int
        let manual: Int
    }

    private static let projects: [Project] = [
        Project(name: "Учёба и чтение", tasks: [
            Sample(title: "Разобраться в управлении состоянием SwiftUI",
                   next: "Собрать пример с двумя связанными экранами",
                   goal: 45, timer: 20, manual: 0),
            Sample(title: "Практиковать английский для рабочих встреч",
                   next: "Пересказать заметку и записать новые выражения",
                   goal: 30, timer: 10, manual: 5),
            Sample(title: "Прочитать книгу „Атомные привычки“",
                   next: "Прочитать главу о системе маленьких шагов",
                   goal: 60, timer: 35, manual: 0),
            Sample(title: "Закрепить основы композиции интерфейсов",
                   next: "Разобрать иерархию одного рабочего экрана",
                   goal: 60, timer: 75, manual: 0),
            Sample(title: "Собрать конспект по проектированию привычек",
                   next: "Свести заметки из первых трёх глав",
                   goal: 0, timer: 15, manual: 0),
        ]),
        Project(name: "Focus Desk", tasks: [
            Sample(title: "Сделать создание первой задачи понятнее",
                   next: "Проверить форму на человеке без знакомства с приложением",
                   goal: 90, timer: 40, manual: 0),
            Sample(title: "Уточнить цветовые акценты на карточках задач",
                   next: "Сравнить выбранную и работающую карточки",
                   goal: 60, timer: 25, manual: 0),
            Sample(title: "Проверить восстановление данных после обновления",
                   next: "Открыть тестовую резервную копию в отдельном окружении",
                   goal: 0, timer: 30, manual: 0),
            Sample(title: "Подготовить сценарии для участников небольшой беты",
                   next: "Описать создание задачи и запуск таймера",
                   goal: 60, timer: 40, manual: 20),
            Sample(title: "Собрать страницу с описанием пользы Focus Desk",
                   next: "Написать три примера повседневного использования",
                   goal: 45, timer: 0, manual: 0),
        ]),
        Project(name: "Работа с клиентами", tasks: [
            Sample(title: "Подготовить предложение по обновлению личного кабинета",
                   next: "Сформулировать проблему и ожидаемый результат",
                   goal: 90, timer: 55, manual: 0),
            Sample(title: "Разобрать обратную связь по последнему прототипу",
                   next: "Сгруппировать замечания по пользовательским сценариям",
                   goal: 60, timer: 20, manual: 10),
            Sample(title: "Согласовать структуру отчёта для руководителей",
                   next: "Отправить список показателей на обсуждение",
                   goal: 0, timer: 0, manual: 0),
            Sample(title: "Проверить адаптивность экрана оформления заказа",
                   next: "Пройти сценарий на узком окне и с клавиатурой",
                   goal: 60, timer: 15, manual: 0),
            Sample(title: "Подготовить материалы к встрече по итогам недели",
                   next: "Выписать решения и оставшиеся вопросы",
                   goal: 30, timer: 0, manual: 0),
        ]),
        Project(name: "Личные дела", tasks: [
            Sample(title: "Поддерживать порядок в личных документах",
                   next: "Разобрать папку с новыми квитанциями",
                   goal: 20, timer: 10, manual: 0),
            Sample(title: "Спланировать расходы на следующий месяц",
                   next: "Сверить регулярные платежи и подписки",
                   goal: 0, timer: 20, manual: 0),
            Sample(title: "Восстановить привычку ежедневной прогулки",
                   next: "Пройти привычный маршрут после обеда",
                   goal: 45, timer: 30, manual: 0),
            Sample(title: "Выбрать фотографии для семейного альбома",
                   next: "Отметить лучшие снимки из последней поездки",
                   goal: 30, timer: 0, manual: 15),
            Sample(title: "Подготовить список вещей для короткой поездки",
                   next: "Проверить документы и зарядные устройства",
                   goal: 0, timer: 0, manual: 0),
        ]),
    ]
}
#endif
