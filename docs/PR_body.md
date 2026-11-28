# lab2/testbench: SPI Master (VHDL) і тестбенч

Лабораторна робота № III з АПКС, варіант 9: протокол SPI, мова VHDL. Лінчевський І. І., КІ-406.

## Що в PR

- `src/`: SPI Master: передавач `spi_master_tx` (автомат на 6 станів, SCK, SS, MOSI), подільник `spi_clk_div`, приймач `spi_master_rx` (MISO), верхній рівень `spi_master`. Усі 4 режими SPI, f_SCK = f_clk / (2·CLK_DIV), кілька байтів одним кадром.
- `tb/`: тестбенч (clk 100 МГц, reset, 28 байтів у 4 режимах), модель веденого SPI з перевіркою таймінгів, самоперевірка через assert.
- `docs/`: звіт, рисунки, налаштування GTKWave.

## Результати симуляції (GHDL)

`checks passed=1023 failed=0`, `TEST PASSED`. На трьох швидкостях (CLK_DIV = 1, 4, 5) разом 3069 перевірок без збою. Контрольний прогін з навмисною помилкою впав зі 107 збоями.

## Осцилограми (GTKWave, режим 0: ведучий шле A5, ведений відповідає 5A)

![GTKWave](https://github.com/Vatsonio/apks-lab3-spi-vhdl/blob/feature/develop/3-spi-master/docs/gtkwave_mode0.png?raw=true)

## Автомат станів передавача

![FSM](https://github.com/Vatsonio/apks-lab3-spi-vhdl/blob/feature/develop/3-spi-master/docs/fsm_tx.png?raw=true)