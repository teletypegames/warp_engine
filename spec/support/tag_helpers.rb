module TagHelpers
  def self.included(base)
    base.before { declare_tags }
    base.after { WarpEngine.config.tags.clear }
  end

  def declare_tags
    WarpEngine.config.tag(:origin, label: "Origin", description: "Original idea or adaptation?") do
      value :original,   label: "Original idea", badge_label: "Original",   abbr: "ORIG"
      value :adaptation, label: "Adaptation",    badge_label: "Adaptation", abbr: "ADPT"
    end
    WarpEngine.config.tag(:content, label: "Content") do
      value :ai_generated, label: "AI-generated content", badge_label: "AI-generated", abbr: "AI", badge: "ai"
      value :ai_assisted,  label: "AI-assisted content",  badge_label: "AI-assisted",  abbr: "AI/H", badge: "ai"
      value :handwritten,  label: "Handwritten content",  badge_label: "Handmade",     abbr: "HAND"
    end
  end
end
