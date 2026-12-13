# SPI（Serial Peripheral Interface）クラス
#
# SPIバスをサポートするクラス．8ビット単位で転送するマスターデバイスとして動作する．
# チップセレクトはSPIクラスでは扱わないため，GPIOクラスで制御する．
#
# APIガイドは下記を参照:
# - https://github.com/mruby/microcontroller-peripheral-interface-guide
#
# @example 基本的な使い方
#   # デフォルトの設定でSPIオブジェクトを生成
#   spi = SPI.new()
#
#   # 2バイト書き込み
#   spi.write(0x30, 0xa2)
#
#   # 32バイト読み込み
#   data = spi.read(32)
class SPI
  # ビット順定数
  MSB_FIRST = 1   # MSBファースト
  # LSB_FIRST = 0 # LSBファースト：SDKは非対応（PL022はMSBファーストのみ）

  # GPIOの機能定数
  GPIO_FUNC_SPI = 1

  # クロック番号定数
  CLOCK_INDEX_CLK_PERI = 6

  attr_reader :unit, :frequency, :mode, :first_bit, :sck_pin, :tx_pin, :rx_pin

  # 指定された物理ユニットでSPIオブジェクトの生成
  #
  # @param id [Integer] 物理ユニット番号（0または1，デフォルト: 0）
  # @param unit [Integer] ユニット番号（idのエイリアス）
  # @param frequency [Integer] SPI周波数（Hz単位，デフォルト: 1MHz）
  # @param mode [Integer] SPIモード（0〜3，デフォルト: 0）
  # @param first_bit [Integer] ビット順（MSB_FIRSTのみ，デフォルト: MSB_FIRST）
  # @param sck_pin [Integer] SCKピン番号（デフォルト: SPI0は18，SPI1は10）
  # @param tx_pin [Integer] TXピン番号（デフォルト: SPI0は19，SPI1は11）
  # @param rx_pin [Integer] RXピン番号（デフォルト: SPI0は16，SPI1は8）
  # @raise [ArgumentError] first_bitがMSB_FIRST以外の場合
  #
  # RP2040/RP2350 SPI対応ピン（ボードが使用するGPIO23〜25,29を除く）:
  #   SPI0: SCK=2,6,18,22 | TX=3,7,19   | RX=0,4,16,20
  #   SPI1: SCK=10,14,26  | TX=11,15,27 | RX=8,12,28
  #
  # @example
  #   spi = SPI.new
  #
  #   # ユニット1のSPIデバイスを周波数10MHzで使用
  #   spi1 = SPI.new(unit: 1, frequency: 10_000_000)
  def initialize(id = nil, unit: nil, frequency: 1_000_000, mode: 0, first_bit: MSB_FIRST, sck_pin: nil, tx_pin: nil, rx_pin: nil)
    # ビット順はMSB_FIRSTのみ対応（LSB_FIRSTはSDKが非対応）
    if first_bit != MSB_FIRST
      raise ArgumentError, "Invalid first_bit: #{first_bit}"
    end

    @unit = (unit || id || 0).to_i

    # 周波数はPico SDKのパラメータ範囲に収める
    # （clk_peri / (254 * 256) < frequency <= clk_peri）
    clk_peri = mrbc_pico_clock_get_hz(CLOCK_INDEX_CLK_PERI)
    @frequency = frequency.to_i.clamp(clk_peri / (254 * 256) + 1, clk_peri)

    @mode = mode.to_i.clamp(0, 3)
    @first_bit = first_bit

    # デフォルトピンの設定
    # SPI0はボード定義（PICO_DEFAULT_SPI_SCK_PIN, PICO_DEFAULT_SPI_TX_PIN, PICO_DEFAULT_SPI_RX_PIN）に合わせる
    if @unit == 0
      @sck_pin = sck_pin || 18
      @tx_pin = tx_pin || 19
      @rx_pin = rx_pin || 16
    else
      @sck_pin = sck_pin || 10
      @tx_pin = tx_pin || 11
      @rx_pin = rx_pin || 8
    end

    # SPI初期化
    actual_freq = mrbc_pico_spi_init(@unit, @frequency)
    @frequency = actual_freq

    # SPIフォーマット設定（モードの上位ビット: CPOL，下位ビット: CPHA）
    mrbc_pico_spi_set_format(@unit, 8, @mode >> 1, @mode & 1, @first_bit)

    # GPIOピンをSPI機能に設定
    mrbc_pico_gpio_set_function(@sck_pin, GPIO_FUNC_SPI)
    mrbc_pico_gpio_set_function(@tx_pin, GPIO_FUNC_SPI)
    mrbc_pico_gpio_set_function(@rx_pin, GPIO_FUNC_SPI)
  end

  # SPIのモード（パラメータ）の変更
  #
  # @param frequency [Integer] SPI周波数（Hz単位）
  # @param mode [Integer] SPIモード（0〜3）
  # @param first_bit [Integer] ビット順（MSB_FIRSTのみ）
  # @raise [ArgumentError] first_bitがMSB_FIRST以外の場合
  #
  # @return [void]
  #
  # @example
  #   spi.setmode(mode: 3)
  def setmode(frequency: nil, mode: nil, first_bit: nil)
    # ビット順はMSB_FIRSTのみ対応（LSB_FIRSTはSDKが非対応）
    if first_bit && first_bit != MSB_FIRST
      raise ArgumentError, "Invalid first_bit: #{first_bit}"
    end

    # 周波数はPico SDKのパラメータ範囲に収める
    # （clk_peri / (254 * 256) < frequency <= clk_peri）
    if frequency
      clk_peri = mrbc_pico_clock_get_hz(CLOCK_INDEX_CLK_PERI)
      @frequency = frequency.to_i.clamp(clk_peri / (254 * 256) + 1, clk_peri)
      actual_freq = mrbc_pico_spi_set_baudrate(@unit, @frequency)
      @frequency = actual_freq
    end

    # SPIフォーマット設定（モードの上位ビット: CPOL，下位ビット: CPHA）
    if mode || first_bit
      @mode = mode.to_i.clamp(0, 3) if mode
      @first_bit = first_bit if first_bit

      mrbc_pico_spi_set_format(@unit, 8, @mode >> 1, @mode & 1, @first_bit)
    end
  end

  # SPIバスからデータの読み込み
  #
  # 読み込み中は0を出力する．
  #
  # @param read_bytes [Integer] 読み込むバイト数
  #
  # @return [String] 読み込んだデータ（バイナリ文字列）
  #
  # @example
  #   # 32バイト読み込み
  #   data = spi.read(32)
  def read(read_bytes)
    mrbc_pico_spi_read_blocking(@unit, 0, read_bytes)
  end

  # SPIバスへのデータの書き込み
  #
  # @param outputs [Array<Integer>, Integer, String] 書き込むデータ
  #
  # @return [nil]
  #
  # @example
  #   # 2バイト書き込み
  #   spi.write(0x30, 0xa2)
  #
  #   # 文字列で書き込み
  #   spi.write("\x30\xa2")
  #
  #   # EEPROMへの書き込み例
  #   spi.write(0x02, 0xee, 0xad, 0x00, data_string)
  def write(*outputs)
    # バイト列を文字列として構築
    data = ""
    outputs.each do |output|
      if output.is_a?(Array)
        output.each { |e| data << e.to_i.chr }
      elsif output.is_a?(String)
        data << output
      else
        data << output.to_i.chr
      end
    end

    mrbc_pico_spi_write_blocking(@unit, data)
    nil
  end

  # SPIバスへのデータの書き込みと同時読み込み（汎用転送）
  #
  # additional_read_bytesを指定した場合は，outputsに続けてそのバイト数分の0を出力する．
  #
  # @param outputs [Array<Integer>, Integer, String] 書き込むデータ
  # @param additional_read_bytes [Integer] 追加で読み込むバイト数（デフォルト: 0）
  #
  # @return [String] 読み込んだデータ（バイナリ文字列）
  #
  # @example
  #   # 1バイト書き込みながら読み込み，続けて1バイト読み込み（2バイトの文字列が返る）
  #   data = spi.transfer(0b0000_0101, 1)
  def transfer(outputs, additional_read_bytes = 0)
    # バイト列を文字列として構築
    data = ""
    if outputs.is_a?(Array)
      outputs.each { |e| data << e.to_i.chr }
    elsif outputs.is_a?(String)
      data << outputs
    else
      data << outputs.to_i.chr
    end
    additional_read_bytes.times { data << 0.chr }

    mrbc_pico_spi_write_read_blocking(@unit, data)
  end

  # SPIインターフェースの無効化
  #
  # @return [void]
  #
  # @example
  #   spi.deinit
  def deinit
    mrbc_pico_spi_deinit(@unit)
  end
end
