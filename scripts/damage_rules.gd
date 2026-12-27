class_name DamageRules
## Công thức sát thương. Không biết gì về máy hay đất.


## Đất đá văng xa chừng này lần bán kính hố.
const SPLASH_REACH := 2.55


## Đất đá văng từ hố: giảm đều từ mức tối đa ở tâm về 0 ở SPLASH_REACH lần bán kính hố.
static func splash(distance: float, crater_radius: float, c: Tuning) -> float:
	if crater_radius <= 0.0:
		return 0.0
	return c.splash_max * maxf(0.0, 1.0 - distance / (SPLASH_REACH * crater_radius))
