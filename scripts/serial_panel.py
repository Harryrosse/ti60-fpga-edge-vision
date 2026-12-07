"""Chinese Ti60 UART panel using Efinity's bundled Tk and pyserial."""
import tkinter as tk
from tkinter import ttk, messagebox
from tkinter.scrolledtext import ScrolledText
from collections import deque
from datetime import datetime
import serial
from serial.tools import list_ports

ALLOWED = set('01234567+-mMfFtTrR')

class SerialPanel:
    def __init__(self, root):
        self.root = root
        self.uart = None
        self.pending = deque()
        self.port_map = {}
        root.title('Ti60 FPGA 串口控制面板 · 边缘检测优化版 · 稳定显示与平滑切换')
        root.geometry('860x900')
        root.minsize(780, 720)
        style = ttk.Style(root)
        style.theme_use('clam')
        style.configure('.', font=('Microsoft YaHei UI', 10))
        style.configure('TButton', padding=(8, 6))
        main = ttk.Frame(root, padding=16)
        main.pack(fill='both', expand=True)
        ttk.Label(main, text='Ti60 实时边缘检测 · 串口控制', font=('Microsoft YaHei UI', 18, 'bold')).pack(anchor='w')
        ttk.Label(main, text='115200 波特率 · 8 数据位 · 无校验 · 1 停止位 · 无流控').pack(anchor='w', pady=(6, 10))
        row = ttk.Frame(main)
        row.pack(fill='x')
        self.ports = ttk.Combobox(row, state='readonly')
        self.ports.pack(side='left', fill='x', expand=True)
        ttk.Button(row, text='刷新串口', command=self.refresh_ports).pack(side='left', padx=6)
        self.connect_button = ttk.Button(row, text='打开串口', command=self.toggle_connection)
        self.connect_button.pack(side='left')
        self.status = tk.StringVar(value='尚未连接；打开串口后再选择功能。')
        ttk.Label(main, textvariable=self.status).pack(anchor='w', pady=8)
        recognition = ttk.LabelFrame(main, text='扩展演示 · 圆 / 矩形 / 正方形 / 三角形 / 五角星', padding=8)
        recognition_actions = [
            ('7 开始图形识别', 'r7'),
            ('内部矩形识别测试', 'rt7'),
            ('弱轮廓识别（128）', 'r7----'),
        ]
        for column, (label, command) in enumerate(recognition_actions):
            ttk.Button(recognition, text=label, command=lambda cmd=command: self.enqueue(cmd)).grid(
                row=0, column=column, sticky='ew', padx=3, pady=3)
            recognition.columnconfigure(column, weight=1)
        ttk.Label(recognition, text='模式切换默认八帧渐变；Canny就绪后进入。识别通常需稳定三帧，蓝框内一次放一个图形；内部测试仅为矩形。',
                  wraplength=780).grid(row=1, column=0, columnspan=3, sticky='w', pady=(5, 0))
        grid = ttk.LabelFrame(main, text='实时边缘检测 · 模式与参数', padding=8)
        grid.pack(fill='x')
        recognition.pack(fill='x', pady=(10, 0))
        actions = [
            ('0 灰度/边缘分屏', '0'), ('1 Sobel 边缘', '1'), ('2 彩色红边叠加', '2'),
            ('3 Canny 中央区域', '3'), ('4 彩色显示', '4'), ('5 灰度', '5'),
            ('6 中值灰度', '6'), ('+ 提高阈值', '+'), ('− 降低阈值', '-'),
            ('切换中值滤波', 'm'), ('冻结 / 恢复', 'f'), ('切换内部测试图', 't'),
            ('恢复默认设置', 'r'), ('内部矩形 + 叠加', 'rt2'), ('真实摄像头 + 叠加', 'r2'),
            ('细节对比（中值关）', 'r2m'), ('低阈值对比（112）', 'r2------'),
            ('Canny 细节（128）', 'r3----'), ('Canny 均衡（160）', 'r3'),
            ('Canny 简洁（208）', 'r3++++++'),
            ('真实摄像头原图', 'r4'),
        ]
        for index, (label, command) in enumerate(actions):
            ttk.Button(grid, text=label, command=lambda cmd=command: self.enqueue(cmd)).grid(row=index//3, column=index%3, sticky='ew', padx=3, pady=3)
        for column in range(3):
            grid.columnconfigure(column, weight=1)
        ttk.Label(main, text='按钮发送普通文本。m / f / t 是切换操作。低阈值或关闭中值可能增加噪点。\n绿色框需要识别到形状；可先点“内部矩形 + 叠加”检查。', wraplength=770).pack(anchor='w', pady=10)
        send_row = ttk.Frame(main)
        send_row.pack(fill='x')
        self.command = ttk.Entry(send_row)
        self.command.pack(side='left', fill='x', expand=True)
        self.command.bind('<Return>', lambda event: self.send_input())
        ttk.Button(send_row, text='发送文本', command=self.send_input).pack(side='left', padx=(6,0))
        ttk.Label(main, text='可输入 r7、rt7、r4、2、+ 等普通文本命令，无需引号。').pack(anchor='w', pady=(4, 8))
        self.log = ScrolledText(main, height=7, state='disabled', font=('Consolas', 10))
        self.log.pack(fill='both', expand=True)
        root.protocol('WM_DELETE_WINDOW', self.close)
        self.refresh_ports()
        root.after(25, self.read_serial)
        root.after(80, self.send_next)

    def note(self, message):
        self.log.configure(state='normal')
        self.log.insert('end', datetime.now().strftime('%H:%M:%S ') + message + '\n')
        if int(self.log.index('end-1c').split('.')[0]) > 500:
            self.log.delete('1.0', '2.0')
        self.log.see('end')
        self.log.configure(state='disabled')

    def refresh_ports(self):
        previous = self.ports.get()
        values = []
        self.port_map.clear()
        for port in list_ports.comports():
            label = f'{port.device} — {port.description}'
            self.port_map[label] = port.device
            values.append(label)
        self.ports['values'] = values
        if previous in values:
            self.ports.set(previous)
        elif values:
            self.ports.set(next((label for label in values if self.port_map[label]=='COM3'), values[0]))
        else:
            self.ports.set('')

    def toggle_connection(self):
        if self.uart:
            self.disconnect()
            return
        port = self.port_map.get(self.ports.get())
        if not port:
            messagebox.showinfo('没有串口', '请连接开发板 UART USB 接口，再刷新串口。', parent=self.root)
            return
        connection = serial.Serial(port=None, baudrate=115200, bytesize=serial.EIGHTBITS,
                                   parity=serial.PARITY_NONE, stopbits=serial.STOPBITS_ONE,
                                   timeout=0, write_timeout=0.5, xonxoff=False, rtscts=False, dsrdtr=False)
        connection.dtr = False
        connection.rts = False
        try:
            connection.port = port
            connection.open()
        except (serial.SerialException, OSError) as error:
            connection.close()
            messagebox.showerror('串口未打开', f'{error}\n\n若被占用，请关闭其他串口工具。', parent=self.root)
            return
        self.uart = connection
        self.ports.configure(state='disabled')
        self.connect_button.configure(text='关闭串口')
        self.status.set(f'已连接 {port} · 115200 / 8N1 / 无流控')
        self.note(f'已打开 {port}，未自动发送任何命令。')

    def disconnect(self):
        self.pending.clear()
        if self.uart:
            self.uart.close()
            self.uart = None
        self.ports.configure(state='readonly')
        self.connect_button.configure(text='打开串口')
        self.status.set('串口已关闭。')

    def enqueue(self, command):
        if not command:
            return False
        if any(ch not in ALLOWED for ch in command):
            messagebox.showinfo('命令格式', '支持 0～7、+、-、m、f、t、r，字母可大写。', parent=self.root)
            return False
        if not self.uart:
            messagebox.showinfo('尚未连接', '先选择串口并点击“打开串口”。', parent=self.root)
            return False
        self.pending.extend(command)
        return True

    def send_input(self):
        if self.enqueue(self.command.get().strip()):
            self.command.delete(0, 'end')

    def send_next(self):
        if self.uart and self.pending:
            character = self.pending.popleft()
            try:
                self.uart.write(character.encode('ascii'))
                self.note('发送：' + character)
            except (serial.SerialException, OSError) as error:
                self.note('发送失败：' + str(error))
                self.disconnect()
        self.root.after(80, self.send_next)

    def read_serial(self):
        if self.uart:
            try:
                count = self.uart.in_waiting
                if count:
                    data = self.uart.read(count)
                    self.note('接收：' + repr(data.decode('ascii', errors='replace')))
            except (serial.SerialException, OSError) as error:
                self.note('连接中断：' + str(error))
                self.disconnect()
        self.root.after(25, self.read_serial)

    def close(self):
        self.disconnect()
        self.root.destroy()

if __name__ == '__main__':
    root = tk.Tk()
    panel = SerialPanel(root)
    root.mainloop()
