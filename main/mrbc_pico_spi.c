/*! @file
  @brief Raspberry Pi Pico向けmruby/c SPIの関数群

  SPI（Serial Peripheral Interface）バスをサポートするクラス．
  8ビット単位で転送するマスターデバイスとして動作する．
  Ruby向けクラス・メソッドはRubyコードにて実装される．

  APIガイドは下記を参照:
  - https://github.com/mruby/microcontroller-peripheral-interface-guide

  pico-sdkのAPIは下記を参照:
  - https://www.raspberrypi.com/documentation/pico-sdk/hardware.html
*/

#include "mrbc_pico_spi.h"
#include "mrubyc.h"
#include "pico/stdlib.h"
#include "hardware/spi.h"
#include <stdio.h>

/*! @brief mrbc_pico_spi_init(unit, frequency) SPIインターフェースの初期化

  @param unit SPIユニット番号（0または1）
  @param frequency SPI周波数（Hz単位）
  @return 実際に設定された周波数
*/
void mrbc_pico_spi_init(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  int frequency = GET_INT_ARG(2);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  uint actual_freq = spi_init(spi, frequency);

  SET_INT_RETURN(actual_freq);
}

/*! @brief mrbc_pico_spi_deinit(unit) SPIインターフェースの無効化

  @param unit SPIユニット番号（0または1）
  @return void
*/
void mrbc_pico_spi_deinit(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  spi_deinit(spi);
}

/*! @brief mrbc_pico_spi_set_baudrate(unit, frequency) SPI周波数の設定

  @param unit SPIユニット番号（0または1）
  @param frequency SPI周波数（Hz単位）
  @return 実際に設定された周波数
*/
void mrbc_pico_spi_set_baudrate(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  int frequency = GET_INT_ARG(2);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  uint actual_freq = spi_set_baudrate(spi, frequency);

  SET_INT_RETURN(actual_freq);
}

/*! @brief mrbc_pico_spi_set_format(unit, data_bits, cpol, cpha, order) SPIフォーマットの設定

  @param unit SPIユニット番号（0または1）
  @param data_bits データビット数（4〜16）
  @param cpol クロック極性（0または1）
  @param cpha クロック位相（0または1）
  @param order ビット順（0: LSB_FIRST，1: MSB_FIRST）
  @return void
*/
void mrbc_pico_spi_set_format(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  int data_bits = GET_INT_ARG(2);
  int cpol = GET_INT_ARG(3);
  int cpha = GET_INT_ARG(4);
  int order = GET_INT_ARG(5);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  spi_cpol_t spi_cpol = (cpol == 1) ? SPI_CPOL_1 : SPI_CPOL_0;
  spi_cpha_t spi_cpha = (cpha == 1) ? SPI_CPHA_1 : SPI_CPHA_0;
  spi_order_t spi_order = (order == 1) ? SPI_MSB_FIRST : SPI_LSB_FIRST;

  spi_set_format(spi, data_bits, spi_cpol, spi_cpha, spi_order);
}

/*! @brief mrbc_pico_spi_write_blocking(unit, str) SPIデバイスへのバイト列の書き込み

  @param unit SPIユニット番号（0または1）
  @param str 書き込むデータ（バイト列をStringとして）
  @return 書き込んだバイト数
*/
void mrbc_pico_spi_write_blocking(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  mrb_value str = GET_ARG(2);

  uint8_t *buf = (uint8_t *)mrbc_string_cstr(&str);
  int len = mrbc_string_size(&str);
  if (len <= 0) {
    SET_INT_RETURN(0);
    return;
  }

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  int result = spi_write_blocking(spi, buf, len);
  SET_INT_RETURN(result);
}

/*! @brief mrbc_pico_spi_read_blocking(unit, repeated_tx_data, len) SPIデバイスからのバイト列の読み込み

  @param unit SPIユニット番号（0または1）
  @param repeated_tx_data 読み込み中に出力するデータ
  @param len 読み込むバイト数
  @return 読み込んだデータ（バイト列をStringとして）．エラーの場合は空文字列
*/
void mrbc_pico_spi_read_blocking(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  int repeated_tx_data = GET_INT_ARG(2);
  int len = GET_INT_ARG(3);

  if (len <= 0) {
    SET_RETURN(mrbc_string_new(vm, "", 0));
    return;
  }

  // 先にStringを確保し，内部バッファに直接読み込む
  mrb_value rval = mrbc_string_new(vm, NULL, len);
  if (rval.string == NULL) {
    SET_RETURN(mrbc_string_new(vm, "", 0));
    return;
  }
  uint8_t *buf = (uint8_t *)mrbc_string_cstr(&rval);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  spi_read_blocking(spi, repeated_tx_data, buf, len);
  SET_RETURN(rval);
}

/*! @brief mrbc_pico_spi_write_read_blocking(unit, str) SPIデバイスへのバイト列の書き込みと同時読み込み

  @param unit SPIユニット番号（0または1）
  @param str 書き込むデータ（バイト列をStringとして）
  @return 読み込んだデータ（バイト列をStringとして）．エラーの場合は空文字列
*/
void mrbc_pico_spi_write_read_blocking(mrb_vm* vm, mrb_value* v, int argc)
{
  int unit = GET_INT_ARG(1);
  mrb_value str = GET_ARG(2);

  uint8_t *src = (uint8_t *)mrbc_string_cstr(&str);
  int len = mrbc_string_size(&str);
  if (len <= 0) {
    SET_RETURN(mrbc_string_new(vm, "", 0));
    return;
  }

  // 先にStringを確保し，内部バッファに直接読み込む
  mrb_value rval = mrbc_string_new(vm, NULL, len);
  if (rval.string == NULL) {
    SET_RETURN(mrbc_string_new(vm, "", 0));
    return;
  }
  uint8_t *dst = (uint8_t *)mrbc_string_cstr(&rval);

  spi_inst_t *spi = (unit == 0) ? spi0 : spi1;
  spi_write_read_blocking(spi, src, dst, len);
  SET_RETURN(rval);
}

/** @brief C関数のRubyへの公開

  @param vm mruby/c VM
*/
void mrbc_pico_spi_gem_init(struct VM* vm)
{
  // pico-sdk SPIメソッドのRubyポーティング
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_init", mrbc_pico_spi_init);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_deinit", mrbc_pico_spi_deinit);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_set_baudrate", mrbc_pico_spi_set_baudrate);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_set_format", mrbc_pico_spi_set_format);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_write_blocking", mrbc_pico_spi_write_blocking);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_read_blocking", mrbc_pico_spi_read_blocking);
  mrbc_define_method(0, mrbc_class_object, "mrbc_pico_spi_write_read_blocking", mrbc_pico_spi_write_read_blocking);
}
