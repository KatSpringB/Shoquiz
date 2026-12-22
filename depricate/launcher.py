# launcher.py

import os

print("\n Chumash Shoreshim Studying\n")
print("1: Study Sheet")
print("2: Quiz")
choice = input("\nEnter 1 or 2: ")

if choice == "1":
    os.system("python3 /Users/mickeygelb/Documents/shoresh/study_sheet.py")
elif choice == "2":
    os.system("python3 /Users/mickeygelb/Documents/shoresh/quiz.py")
else:
    print(" Invalid choice. Please run the script again.")