extension HomeSection {
    var icon: PageIcon? {
        switch self {
        case .groceriesPage: .groceries
        case .discoverPage: .discover
        case .planPage: .plan
        case .recipesPage: .recipes
        case .drinksPage: .drinks
        default: nil
        }
    }
}
