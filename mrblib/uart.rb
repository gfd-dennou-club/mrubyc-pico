# UART（Universal Asynchronous Receiver-Transmitter）クラス
#
# 非同期シリアル通信をサポートするクラス．
# デフォルト設定: ボーレート9600，データ8ビット，ストップビット1，パリティなし，フロー制御なし．
#
# APIガイドは下記を参照:
# - https://github.com/mruby/microcontroller-peripheral-interface-guide
#
# @example 基本的な使い方
#   # UART1を全てデフォルトパラメータで使う
#   uart1 = UART.new(1)
#
#   # データを送信する
#   uart1.write("Hello, UART!\n")
#
#   # データを受信する（10バイト）
#   data = uart1.read(10)
class UART
  # パラメータ用定数
  NONE = 0    # パリティなし・フロー制御なし
  EVEN = 1    # 偶数パリティ
  ODD = 2     # 奇数パリティ
  RTSCTS = 3  # RTS/CTSハードウェアフロー制御

  # GPIOの機能定数
  GPIO_FUNC_UART = 2

  attr_reader :unit, :baudrate, :data_bits, :stop_bits, :parity, :flow_control

  # 指定された物理ユニットでUARTオブジェクトの生成
  #
  # @param id [Integer] 物理ユニット番号（0または1，省略時は1を推奨）
  # @param baudrate [Integer] ボーレート（bps単位，デフォルト: 9600）
  # @param baud [Integer] baudrateのエイリアス
  # @param data_bits [Integer] データビット数（5〜8，デフォルト: 8）
  # @param stop_bits [Integer] ストップビット数（1または2，デフォルト: 1）
  # @param parity [Integer] パリティビット（NONE, EVEN, ODD，デフォルト: NONE）
  # @param flow_control [Integer] フロー制御（NONE, RTSCTS，デフォルト: NONE）
  # @param unit [Integer] ユニット番号（idのエイリアス）
  # @param txd_pin [Integer] TxDピン番号（オプション）
  # @param rxd_pin [Integer] RxDピン番号（オプション）
  # @param rts_pin [Integer] RTSピン番号（RTSCTSの場合は必須）
  # @param cts_pin [Integer] CTSピン番号（RTSCTSの場合は必須）
  # @raise [ArgumentError] RTSCTSでrts_pinまたはcts_pinが未指定の場合
  #
  # RP2040/RP2350 UART対応ピン（ボードが使用するGPIO23〜25,29を除く）:
  #   UART0: TX=0,12,16,28  RX=1,13,17  CTS=2,14,18     RTS=3,15,19
  #   UART1: TX=4,8,20      RX=5,9,21   CTS=6,10,22,26  RTS=7,11,27
  #
  # @example
  #   uart1 = UART.new(1)
  #
  #   # ユニット1のUARTデバイスをボーレート19200bps，偶数パリティで使用
  #   uart2 = UART.new(1, baudrate: 19200, parity: UART::EVEN)
  def initialize(id = nil, baudrate: 9600, baud: nil, data_bits: 8, stop_bits: 1, parity: NONE, flow_control: NONE, unit: nil, txd_pin: nil, rxd_pin: nil, rts_pin: nil, cts_pin: nil)
    # RTS/CTSピンはボード定義にデフォルトがないため指定必須
    if flow_control == RTSCTS && (rts_pin.nil? || cts_pin.nil?)
      raise ArgumentError, "rts_pin and cts_pin must be specified for RTSCTS"
    end

    @unit = (unit || id || 1).to_i
    @baudrate = (baud || baudrate).to_i
    @data_bits = data_bits.to_i.clamp(5, 8)
    @stop_bits = stop_bits.to_i.clamp(1, 2)
    @parity = parity.to_i.clamp(0, 2)
    @flow_control = flow_control

    # デフォルトピンの設定
    if @unit == 0
      @txd_pin = txd_pin || 0
      @rxd_pin = rxd_pin || 1
    else
      @txd_pin = txd_pin || 4
      @rxd_pin = rxd_pin || 5
    end
    @rts_pin = rts_pin
    @cts_pin = cts_pin

    # UART初期化
    actual_baud = mrbc_pico_uart_init(@unit, @baudrate)
    @baudrate = actual_baud

    # フロー制御を無効化
    mrbc_pico_uart_set_hw_flow(@unit, 0, 0)

    # UARTフォーマット設定
    mrbc_pico_uart_set_format(@unit, @data_bits, @stop_bits, @parity)

    # GPIOピンをUART機能に設定
    mrbc_pico_gpio_set_function(@txd_pin, GPIO_FUNC_UART)
    mrbc_pico_gpio_set_function(@rxd_pin, GPIO_FUNC_UART)

    # ハードウェアフロー制御の設定
    if @flow_control == RTSCTS
      mrbc_pico_gpio_set_function(@rts_pin, GPIO_FUNC_UART)
      mrbc_pico_gpio_set_function(@cts_pin, GPIO_FUNC_UART)
      mrbc_pico_uart_set_hw_flow(@unit, 1, 1)
    end
  end

  # UARTのモード（パラメータ）の変更
  #
  # @param baudrate [Integer] ボーレート（bps単位）
  # @param data_bits [Integer] データビット数（5〜8）
  # @param stop_bits [Integer] ストップビット数（1または2）
  # @param parity [Integer] パリティビット（NONE, EVEN, ODD）
  # @param flow_control [Integer] フロー制御（NONE, RTSCTS）
  # @param rts_pin [Integer] RTSピン番号（RTSCTSの場合は必須，設定済みなら省略可）
  # @param cts_pin [Integer] CTSピン番号（RTSCTSの場合は必須，設定済みなら省略可）
  # @raise [ArgumentError] RTSCTSでrts_pinまたはcts_pinが未指定の場合
  #
  # @return [void]
  #
  # @example
  #   uart1.setmode(baudrate: 38400)
  def setmode(baudrate: nil, data_bits: nil, stop_bits: nil, parity: nil, flow_control: nil, rts_pin: nil, cts_pin: nil)
    # RTS/CTSピンはボード定義にデフォルトがないため指定必須
    if flow_control == RTSCTS && ((rts_pin || @rts_pin).nil? || (cts_pin || @cts_pin).nil?)
      raise ArgumentError, "rts_pin and cts_pin must be specified for RTSCTS"
    end

    # UARTボーレート設定
    if baudrate
      @baudrate = baudrate.to_i
      actual_baud = mrbc_pico_uart_set_baudrate(@unit, @baudrate)
      @baudrate = actual_baud
    end

    # UARTフォーマット設定
    if data_bits || stop_bits || parity
      @data_bits = data_bits.to_i.clamp(5, 8) if data_bits
      @stop_bits = stop_bits.to_i.clamp(1, 2) if stop_bits
      @parity = parity.to_i.clamp(0, 2) if parity

      mrbc_pico_uart_set_format(@unit, @data_bits, @stop_bits, @parity)
    end

    # ハードウェアフロー制御の設定
    if flow_control || rts_pin || cts_pin
      @flow_control = flow_control if flow_control
      @rts_pin = rts_pin if rts_pin
      @cts_pin = cts_pin if cts_pin

      if @flow_control == RTSCTS
        mrbc_pico_gpio_set_function(@rts_pin, GPIO_FUNC_UART)
        mrbc_pico_gpio_set_function(@cts_pin, GPIO_FUNC_UART)
        mrbc_pico_uart_set_hw_flow(@unit, 1, 1)
      else
        mrbc_pico_uart_set_hw_flow(@unit, 0, 0)
      end
    end
  end

  # UARTからデータの読み込み（ブロッキング）
  #
  # @param read_bytes [Integer] 読み込むバイト数
  #
  # @return [String] 読み込んだデータ（バイナリ文字列）
  #
  # @example
  #   # 10バイト読み込み
  #   data = uart1.read(10)
  def read(read_bytes)
    result = ""
    read_bytes.times do
      result << mrbc_pico_uart_getc(@unit).chr
    end
    result
  end

  # UARTへのデータの書き込み（ブロッキング）
  #
  # @param string [String, Array<Integer>] 書き込むデータ
  #
  # @return [Integer] 書き込んだバイト数
  #
  # @example
  #   # 文字列を送信
  #   uart1.write("Output string\r\n")
  def write(string)
    count = 0
    if string.is_a?(String)
      string.each_byte do |byte|
        mrbc_pico_uart_putc_raw(@unit, byte)
        count += 1
      end
    elsif string.is_a?(Array)
      string.each do |byte|
        mrbc_pico_uart_putc_raw(@unit, byte)
        count += 1
      end
    end
    count
  end

  # UARTから1行読み込み（ブロッキング）
  #
  # @return [String] 読み込んだ行（改行を含む）
  #
  # @example
  #   line = uart1.gets()
  def gets()
    result = ""
    loop do
      if mrbc_pico_uart_is_readable(@unit) == 1
        ch = mrbc_pico_uart_getc(@unit)
        result << ch.chr
        break if ch == 10  # LF
      end
    end
    result
  end

  # UARTへの1行書き込み（ブロッキング）
  #
  # 引数stringが改行で終わっていない場合は改行コード（LF）を書き込む．
  #
  # @param string [String] 送信する文字列
  #
  # @return [nil]
  #
  # @example
  #   uart1.puts("Output string")
  def puts(string)
    write(string)
    if string.is_a?(String) && !string.end_with?("\n")
      write("\n")
    end
    nil
  end

  # リードバッファの読み込み可能バイト数の取得
  #
  # @return [Integer] 読み込み可能バイト数（簡易実装: readable?の結果を返す）
  #
  # @example
  #   len = uart1.bytes_available()
  def bytes_available()
    mrbc_pico_uart_is_readable(@unit)
  end

  # 1行読み込みが可能かの確認（簡易実装）
  #
  # @return [Boolean] 読み込み可能な場合はtrue，それ以外はfalse
  #
  # @example
  #   if uart1.can_read_line()
  #     line = uart1.gets()
  #   end
  def can_read_line()
    mrbc_pico_uart_is_readable(@unit) == 1
  end

  # 受信バッファのクリア
  #
  # @return [void]
  #
  # @example
  #   uart1.clear_rx_buffer()
  def clear_rx_buffer()
    while mrbc_pico_uart_is_readable(@unit) == 1
      mrbc_pico_uart_getc(@unit)
    end
  end

  # 送信バッファのクリア
  #
  # @return [void]
  #
  # @example
  #   uart1.clear_tx_buffer()
  def clear_tx_buffer()
    # 送信完了まで待つ
    mrbc_pico_uart_tx_wait_blocking(@unit)
  end

  # break信号の送信
  #
  # @param time [Integer, Float] break信号の送信時間（秒単位，デフォルト: 0.1）
  #
  # @return [void]
  #
  # @example
  #   uart1.send_break(0.1)
  def send_break(time = 0.1)
    mrbc_pico_uart_set_break(@unit, 1)
    sleep(time)
    mrbc_pico_uart_set_break(@unit, 0)
  end

  # UARTインターフェースの無効化
  #
  # @return [void]
  #
  # @example
  #   uart1.deinit
  def deinit
    mrbc_pico_uart_deinit(@unit)
  end
end
