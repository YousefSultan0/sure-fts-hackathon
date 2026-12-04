# Madhhab rule sets. Every rule that differs between the schools lives in a
# Zakat::Rules::<Madhhab> class, so adding a school means adding one class.
module Zakat::Rules
  REGISTRY = {
    "shafii" => "Zakat::Rules::Shafii"
  }.freeze

  def self.for(name)
    REGISTRY.fetch(name.to_s).constantize
  end
end
