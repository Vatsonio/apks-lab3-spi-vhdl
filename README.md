# АПКС ЛР3: SPI Master на VHDL

Лінчевський Ігор Ігорович, КІ-406, варіант 9.

Ведучий пристрій SPI (Master) на VHDL-2008: передавач з автоматом на 6 станів, приймач і подільник частоти.
Підтримує режими 0, 1, 2, 3 (CPOL, CPHA), 8 біт, старший біт першим, кілька байтів одним кадром.

![Будова модуля](docs/block.png)

## Файли

| Файл | Що робить |
|---|---|
| `src/spi_clk_div.vhd` | подільник: раз на CLK_DIV тактів дає `tick` |
| `src/spi_master_tx.vhd` | передавач: автомат станів, SCK, SS, MOSI |
| `src/spi_master_rx.vhd` | приймач: збирає байт з MISO, видає `rx_data` і `rx_valid` |
| `src/spi_master.vhd` | верхній модуль, зʼєднує передавач і приймач |
| `tb/tb_spi_pkg.vhd` | таблиці байтів і лічильник перевірок |
| `tb/spi_slave_model.vhd` | модель веденого, перевіряє таймінги |
| `tb/tb_spi_master.vhd` | тестбенч: 4 режими по 7 байтів |
| `docs/` | звіт PDF, рисунки, налаштування GTKWave |

## Симуляція (GHDL і GTKWave)

```
ghdl -a --std=08 src/spi_clk_div.vhd src/spi_master_tx.vhd src/spi_master_rx.vhd src/spi_master.vhd tb/tb_spi_pkg.vhd tb/spi_slave_model.vhd tb/tb_spi_master.vhd
ghdl -r --std=08 tb_spi_master --vcd=wave.vcd
gtkwave wave.vcd docs/gtkwave_view.gtkw
```

Очікуваний результат: `checks passed=1023 failed=0`, `TEST PASSED`.

![GTKWave](docs/gtkwave_mode0.png)

## Синтез (Yosys і nextpnr, Lattice iCE40 HX8K)

55 LUT4, 41 тригер, 79 з 7680 логічних комірок, Fmax близько 187 МГц (потрібно 100 МГц).

![Автомат станів](docs/fsm_tx.png)
